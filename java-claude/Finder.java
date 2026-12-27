import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;

/**
 * Finds a Hamiltonian path from a given vertex by depth-first search.
 *
 * <ul>
 * <li>Block pruning: the head and the unvisited vertices can only be covered
 *     by one path from the head if their biconnected components form a chain
 *     with the head at one end. This also rejects disconnected remainders and
 *     multiple dead ends.
 * <li>Warnsdorff ordering: try the neighbour with the fewest ways onward first.
 * <li>Memoisation: a (visited set, head) state that failed is never retried.
 * </ul>
 *
 * The search is complete, so a null result means that no path exists. It is
 * iterative, so large maps cannot overflow the call stack.
 */
final class Finder {

    /** Bounds the memory used by the memo. The search stays correct when full. */
    private static final int MEMO_LIMIT = 1_000_000;

    private record State(long[] visited, int head) {
        @Override
        public boolean equals(Object other) {
            return other instanceof State s && head == s.head && Arrays.equals(visited, s.visited);
        }

        @Override
        public int hashCode() {
            long hash = head;
            for (long word : visited) {
                hash = (hash ^ word) * 0x9E3779B97F4A7C15L;
            }
            return Long.hashCode(hash);
        }
    }

    private final int[][] adj;
    private final int n;
    private final boolean[] visited;
    private final long[] visitedBits;
    private final Set<State> failed = new HashSet<>();

    // Scratch space for the biconnected component search.
    private final int[] disc;
    private final int[] low;
    private final int[] edge;
    private final int[] dfs;
    private final int[] pending;
    private final int[] blocksOf;
    private final int[] members;
    private final int[] blockEnd;

    private Finder(Graph graph) {
        adj = graph.adj();
        n = graph.size();
        visited = new boolean[n];
        visitedBits = new long[(n + 63) / 64];
        disc = new int[n];
        low = new int[n];
        edge = new int[n];
        dfs = new int[n];
        pending = new int[n];
        blocksOf = new int[n];
        members = new int[2 * n];
        blockEnd = new int[n];
    }

    /** Returns the vertices in the order visited, or null if there is no such path. */
    static int[] find(Graph graph, int start) {
        return new Finder(graph).search(start);
    }

    private int[] search(int start) {
        int[] path = new int[n];
        int[][] moves = new int[n][];
        int[] next = new int[n];
        int[] count = new int[n];
        for (int i = 0; i < n; i++) {
            moves[i] = new int[n == 1 ? 0 : maxDegree()];
        }

        int top = 0;
        path[0] = start;
        flip(start);
        if (n == 1) {
            return path;
        }
        count[0] = expand(start, moves[0]);

        while (top >= 0) {
            if (next[top] < count[top]) {
                int v = moves[top][next[top]++];
                path[++top] = v;
                flip(v);
                if (top == n - 1) {
                    return path;
                }
                next[top] = 0;
                count[top] = expand(v, moves[top]);
            } else {
                int v = path[top--];
                if (failed.size() < MEMO_LIMIT) {
                    failed.add(new State(visitedBits.clone(), v));
                }
                flip(v);
            }
        }
        return null;
    }

    private int maxDegree() {
        int max = 0;
        for (int[] neighbours : adj) {
            max = Math.max(max, neighbours.length);
        }
        return max;
    }

    private void flip(int v) {
        visited[v] = !visited[v];
        visitedBits[v >> 6] ^= 1L << v;
    }

    /** Fills {@code out} with the moves worth trying from head, best first. */
    private int expand(int head, int[] out) {
        if (failed.contains(new State(visitedBits, head)) || !canStillFinish(head)) {
            return 0;
        }
        int size = 0;
        for (int v : adj[head]) {
            if (visited[v]) {
                continue;
            }
            int onward = onward(v);
            int i = size++;
            while (i > 0 && onward(out[i - 1]) > onward) {
                out[i] = out[i - 1];
                i--;
            }
            out[i] = v;
        }
        return size;
    }

    private int onward(int v) {
        int free = 0;
        for (int w : adj[v]) {
            if (!visited[w]) {
                free++;
            }
        }
        return free;
    }

    /**
     * Tarjan's algorithm over the head and the unvisited vertices. True if all
     * of them are connected and their blocks form a chain starting at the head.
     */
    private boolean canStillFinish(int head) {
        int remaining = 1;
        for (int v = 0; v < n; v++) {
            disc[v] = 0;
            blocksOf[v] = 0;
            if (!visited[v]) {
                remaining++;
            }
        }

        int time = 0;
        int depth = 0;
        int held = 0;
        int blocks = 0;
        int used = 0;
        dfs[0] = head;
        edge[head] = 0;
        disc[head] = low[head] = ++time;

        while (depth >= 0) {
            int v = dfs[depth];
            if (edge[v] < adj[v].length) {
                int w = adj[v][edge[v]++];
                if (visited[w] && w != head) {
                    continue;
                }
                if (disc[w] == 0) {
                    disc[w] = low[w] = ++time;
                    edge[w] = 0;
                    dfs[++depth] = w;
                    pending[held++] = w;
                } else {
                    low[v] = Math.min(low[v], disc[w]);
                }
                continue;
            }
            if (--depth < 0) {
                break;
            }
            int parent = dfs[depth];
            low[parent] = Math.min(low[parent], low[v]);
            if (low[v] >= disc[parent]) {
                // v's subtree closes a block that hangs from parent.
                int w;
                do {
                    w = pending[--held];
                    members[used++] = w;
                    if (++blocksOf[w] > 2) {
                        return false;
                    }
                } while (w != v);
                members[used++] = parent;
                if (++blocksOf[parent] > 2) {
                    return false;
                }
                blockEnd[blocks++] = used;
            }
        }

        if (time != remaining || blocksOf[head] != 1) {
            return false;
        }
        int from = 0;
        for (int b = 0; b < blocks; b++) {
            int cuts = 0;
            boolean hasHead = false;
            for (int i = from; i < blockEnd[b]; i++) {
                int v = members[i];
                hasHead |= v == head;
                if (blocksOf[v] == 2) {
                    cuts++;
                }
            }
            if (cuts > (hasHead ? 1 : 2)) {
                return false;
            }
            from = blockEnd[b];
        }
        return true;
    }
}
