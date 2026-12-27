import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.CountedCompleter;
import java.util.concurrent.ForkJoinPool;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Finds a Hamiltonian path by depth-first search, abandoning a partial route as
 * soon as the unvisited regions can no longer be strung out in a single line.
 */
final class RouteFinder implements AutoCloseable {
    /** Subtrees with fewer regions left than this are not worth handing to another thread. */
    private static final int MIN_FORK = 12;

    private final ForkJoinPool pool;

    /** With one thread the search runs entirely on the calling thread. */
    RouteFinder(int threads) {
        if (threads < 1) {
            throw new IllegalArgumentException("threads must be at least 1");
        }
        pool = threads == 1 ? null : new ForkJoinPool(Math.min(threads, 0x7fff));
    }

    @Override
    public void close() {
        if (pool != null) {
            pool.close();
        }
    }

    /**
     * Returns a route from {@code start} visiting every region of {@code regions}
     * exactly once, moving only between bordering regions of that set.
     */
    Optional<List<String>> find(Map<String, List<String>> borders, String start,
                                Collection<String> regions) {
        String[] codes = new LinkedHashSet<>(regions).toArray(String[]::new);
        var index = new HashMap<String, Integer>();
        for (int i = 0; i < codes.length; i++) {
            if (!borders.containsKey(codes[i])) {
                throw new IllegalArgumentException("unknown region: " + codes[i]);
            }
            index.put(codes[i], i);
        }
        Integer first = index.get(start);
        if (first == null) {
            throw new IllegalArgumentException("start is not one of the regions: " + start);
        }
        int[][] graph = new int[codes.length][];
        for (int i = 0; i < codes.length; i++) {
            graph[i] = borders.get(codes[i]).stream()
                    .filter(index::containsKey).mapToInt(index::get).toArray();
        }

        var found = new AtomicReference<int[]>();
        var search = new Search(graph, found);
        search.visit(first);
        if (pool == null) {
            search.run(null);
        } else {
            pool.invoke(new Task(null, search));
        }
        return Optional.ofNullable(found.get())
                .map(path -> Arrays.stream(path).mapToObj(i -> codes[i]).toList());
    }

    /** One branch of the search tree, run by the pool. */
    private static final class Task extends CountedCompleter<Void> {
        private final Search search;

        Task(Task parent, Search search) {
            super(parent);
            this.search = search;
        }

        @Override
        public void compute() {
            search.run(this);
            tryComplete();
        }
    }

    /** The mutable state of one depth-first search. Never shared between threads. */
    private static final class Search {
        private final int[][] graph;
        private final AtomicReference<int[]> found;
        private final boolean[] visited;
        private final int[] path;
        private int length;

        // Scratch space for the feasibility check.
        private final int[] order;
        private final int[] low;
        private int clock;
        private boolean branched;

        Search(int[][] graph, AtomicReference<int[]> found) {
            this.graph = graph;
            this.found = found;
            visited = new boolean[graph.length];
            path = new int[graph.length];
            order = new int[graph.length];
            low = new int[graph.length];
        }

        private Search copy() {
            var other = new Search(graph, found);
            System.arraycopy(visited, 0, other.visited, 0, visited.length);
            System.arraycopy(path, 0, other.path, 0, length);
            other.length = length;
            return other;
        }

        void visit(int region) {
            visited[region] = true;
            path[length++] = region;
        }

        private void unvisit() {
            visited[path[--length]] = false;
        }

        /** Extends the route. {@code task} is null when single-threaded. */
        void run(Task task) {
            if (found.get() != null) {
                return;
            }
            if (length == graph.length) {
                found.compareAndSet(null, path.clone());
                return;
            }
            int here = path[length - 1];
            if (!feasible(here)) {
                return;
            }
            int[] moves = moves(here);
            // Offer other branches to idle threads, keeping the most promising for this one.
            boolean fork = task != null && graph.length - length >= MIN_FORK
                    && Task.getSurplusQueuedTaskCount() <= 2;
            for (int i = fork ? moves.length - 1 : 0; fork && i > 0; i--) {
                Search branch = copy();
                branch.visit(moves[i]);
                task.addToPendingCount(1);
                new Task(task, branch).fork();
            }
            int inline = fork ? Math.min(1, moves.length) : moves.length;
            for (int i = 0; i < inline; i++) {
                visit(moves[i]);
                run(task);
                unvisit();
            }
        }

        /** Unvisited neighbours, those with the fewest onward moves first. */
        private int[] moves(int here) {
            int[] moves = new int[graph[here].length];
            int[] onward = new int[moves.length];
            int count = 0;
            for (int next : graph[here]) {
                if (visited[next]) {
                    continue;
                }
                int degree = 0;
                for (int n : graph[next]) {
                    if (!visited[n]) {
                        degree++;
                    }
                }
                int i = count++;
                for (; i > 0 && onward[i - 1] > degree; i--) {
                    moves[i] = moves[i - 1];
                    onward[i] = onward[i - 1];
                }
                moves[i] = next;
                onward[i] = degree;
            }
            return Arrays.copyOf(moves, count);
        }

        /**
         * A path from {@code here} through all unvisited regions can only exist if
         * they are all reachable and the biconnected blocks of what is left form a
         * single chain starting at {@code here}.
         */
        private boolean feasible(int here) {
            Arrays.fill(order, 0);
            clock = 0;
            branched = false;
            explore(here);
            return !branched && clock == graph.length - length + 1;
        }

        /**
         * Tarjan's cut-vertex search. Returns whether the subtree of {@code v} holds
         * a block boundary, and sets {@code branched} if two subtrees of one vertex
         * do, which means the blocks fork.
         */
        private boolean explore(int v) {
            order[v] = low[v] = ++clock;
            int marked = 0;
            boolean boundaryBelow = false;
            for (int w : graph[v]) {
                if (visited[w] && w != path[length - 1]) {
                    continue;
                }
                if (order[w] == 0) {
                    boolean below = explore(w);
                    low[v] = Math.min(low[v], low[w]);
                    boolean boundary = low[w] >= order[v];
                    if (below || boundary) {
                        marked++;
                    }
                    boundaryBelow |= below || boundary;
                } else {
                    low[v] = Math.min(low[v], order[w]);
                }
            }
            branched |= marked > 1;
            return boundaryBelow;
        }
    }
}
