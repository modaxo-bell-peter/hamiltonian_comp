#include "solver.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <bit>
#include <limits>
#include <stdexcept>
#include <thread>
#include <unordered_set>

namespace tour {
namespace {

// A fixed-width vertex set; W is chosen so small maps fit in one machine word.
template <int W>
struct Bits {
    std::array<std::uint64_t, W> word{};

    void set(int i) { word[i / 64] |= std::uint64_t{1} << (i % 64); }
    void reset(int i) { word[i / 64] &= ~(std::uint64_t{1} << (i % 64)); }
    bool test(int i) const { return word[i / 64] >> (i % 64) & 1; }

    int count() const {
        int n = 0;
        for (auto w : word) n += std::popcount(w);
        return n;
    }

    Bits operator&(const Bits& o) const {
        Bits r;
        for (int i = 0; i < W; ++i) r.word[i] = word[i] & o.word[i];
        return r;
    }

    template <class F>
    void for_each(F&& f) const {
        for (int i = 0; i < W; ++i)
            for (auto w = word[i]; w != 0; w &= w - 1) f(i * 64 + std::countr_zero(w));
    }

    bool operator==(const Bits&) const = default;
};

template <int W>
struct Searcher {
    using Set = Bits<W>;

    struct State {
        Set unvisited;
        int at;
        bool operator==(const State&) const = default;
    };
    struct Hash {
        std::size_t operator()(const State& s) const {
            std::uint64_t h = static_cast<std::uint64_t>(s.at);
            for (auto w : s.unvisited.word) {
                h = (h ^ w) * 0x9E3779B97F4A7C15ULL;
                h ^= h >> 32;
            }
            return h;
        }
    };

    static constexpr std::size_t memo_limit = (std::size_t{1} << 20) / W;

    const std::vector<Set>& adjacent;
    const std::atomic<bool>* stop;
    std::uint64_t budget;
    bool aborted = false;
    std::vector<int> path;
    std::unordered_set<State, Hash> dead;  // states known to lead nowhere

    // Scratch space for the depth-first walk in viable().
    std::array<int, W * 64> order{}, low{};
    Set scope, seen;
    int clock = 0, leaf_blocks = 0, separations = 0;
    bool split = false;

    Searcher(const std::vector<Set>& adj, const std::atomic<bool>* stop_flag = nullptr,
             std::uint64_t node_budget = std::numeric_limits<std::uint64_t>::max())
        : adjacent(adj), stop(stop_flag), budget(node_budget) {}

    // Tarjan's articulation-point walk.
    void walk(int u, bool root) {
        seen.set(u);
        order[u] = low[u] = clock++;
        int children = 0, cut_off = 0;
        (adjacent[u] & scope).for_each([&](int v) {
            if (split) return;
            if (seen.test(v)) {
                low[u] = std::min(low[u], order[v]);
                return;
            }
            ++children;
            const int before = separations;
            walk(v, false);
            low[u] = std::min(low[u], low[v]);
            if (low[v] >= order[u]) {
                ++cut_off;
                if (separations == before) ++leaf_blocks;
                ++separations;
            }
        });
        // A path passes through u once, so removing u may leave at most the
        // part behind and the part ahead; the path's first vertex has only one.
        if (root ? children > 1 : cut_off > 1) split = true;
    }

    // Necessary conditions for a path from `at` covering all of `unvisited`:
    // connected, no vertex splitting it too far, and only one far end.
    bool viable(int at, const Set& unvisited) {
        scope = unvisited;
        scope.set(at);
        seen = {};
        clock = leaf_blocks = separations = 0;
        split = false;
        walk(at, true);
        return !split && leaf_blocks <= 1 && clock == unvisited.count() + 1;
    }

    // Neighbours to try, most constrained first (Warnsdorff's rule).
    int moves(int at, const Set& unvisited, int* out) const {
        std::array<std::pair<int, int>, W * 64> ranked;
        int n = 0;
        (adjacent[at] & unvisited).for_each(
            [&](int v) { ranked[n++] = {(adjacent[v] & unvisited).count(), v}; });
        std::sort(ranked.begin(), ranked.begin() + n);
        for (int i = 0; i < n; ++i) out[i] = ranked[i].second;
        return n;
    }

    // On success `path` holds the route.  `at` is already on the path.
    bool search(int at, Set& unvisited) {
        if (unvisited == Set{}) return true;
        if (budget == 0 || (stop && stop->load(std::memory_order_relaxed))) aborted = true;
        if (aborted) return false;
        --budget;

        const State state{unvisited, at};
        if (dead.contains(state)) return false;
        if (viable(at, unvisited)) {
            std::array<int, W * 64> next;
            const int n = moves(at, unvisited, next.data());
            for (int i = 0; i < n; ++i) {
                unvisited.reset(next[i]);
                path.push_back(next[i]);
                if (search(next[i], unvisited)) return true;
                path.pop_back();
                unvisited.set(next[i]);
            }
        }
        if (!aborted && dead.size() < memo_limit) dead.insert(state);
        return false;
    }
};

template <int W>
struct Task {
    std::vector<int> path;
    Bits<W> unvisited;
};

// Splits the search tree into many subtrees which workers take in turn.
template <int W>
std::optional<std::vector<int>> parallel_search(const std::vector<Bits<W>>& adjacent,
                                                Task<W> root, int threads) {
    const std::size_t wanted = static_cast<std::size_t>(threads) * 64;
    std::vector<Task<W>> tasks{std::move(root)};
    Searcher<W> splitter(adjacent);
    while (tasks.size() < wanted) {
        std::vector<Task<W>> deeper;
        for (const auto& task : tasks) {
            const int at = task.path.back();
            if (task.unvisited == Bits<W>{}) return task.path;
            if (!splitter.viable(at, task.unvisited)) continue;
            std::array<int, W * 64> next;
            const int n = splitter.moves(at, task.unvisited, next.data());
            for (int i = 0; i < n; ++i) {
                Task<W> child = task;
                child.path.push_back(next[i]);
                child.unvisited.reset(next[i]);
                deeper.push_back(std::move(child));
            }
        }
        tasks = std::move(deeper);
        if (tasks.empty()) return std::nullopt;
    }

    std::atomic<std::size_t> next_task{0};
    std::atomic<bool> found{false};
    std::optional<std::vector<int>> route;  // written by the winner only
    {
        std::vector<std::jthread> workers;
        const auto count = std::min<std::size_t>(threads, tasks.size());
        for (std::size_t t = 0; t < count; ++t) {
            workers.emplace_back([&] {
                Searcher<W> searcher(adjacent, &found);
                for (std::size_t i; !found && (i = next_task++) < tasks.size();) {
                    Task<W> task = tasks[i];
                    searcher.path = task.path;
                    if (searcher.search(task.path.back(), task.unvisited) && !found.exchange(true))
                        route = searcher.path;
                }
            });
        }
    }  // joined here
    return route;
}

template <int W>
std::optional<std::vector<int>> solve(const Graph& graph, int start, const SolveOptions& options) {
    std::vector<Bits<W>> adjacent(graph.size());
    Task<W> root{{start}, {}};
    for (std::size_t u = 0; u < graph.size(); ++u) {
        for (int v : graph[u]) adjacent[u].set(v);
        if (static_cast<int>(u) != start) root.unvisited.set(static_cast<int>(u));
    }

    const bool parallel = options.threads > 1;
    Searcher<W> searcher(adjacent, nullptr,
                         parallel ? options.serial_probe
                                  : std::numeric_limits<std::uint64_t>::max());
    searcher.path = root.path;
    auto unvisited = root.unvisited;
    if (searcher.search(start, unvisited)) return searcher.path;
    if (!searcher.aborted) return std::nullopt;
    return parallel_search<W>(adjacent, std::move(root), options.threads);
}

}  // namespace

std::optional<std::vector<int>> find_route(const Graph& graph, int start,
                                           const SolveOptions& options) {
    const auto n = graph.size();
    if (n > max_vertices) throw std::invalid_argument("too many regions (limit 512)");
    if (start < 0 || static_cast<std::size_t>(start) >= n)
        throw std::invalid_argument("start is not in the graph");
    if (n <= 64) return solve<1>(graph, start, options);
    if (n <= 128) return solve<2>(graph, start, options);
    if (n <= 256) return solve<4>(graph, start, options);
    return solve<8>(graph, start, options);
}

}  // namespace tour
