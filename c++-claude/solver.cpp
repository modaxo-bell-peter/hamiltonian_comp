// Depth-first search with backtracking. Two things keep it fast:
//   * a partial route is abandoned as soon as the unvisited part of the map
//     provably cannot be covered by a single path (see Search::feasible);
//   * positions already shown to be dead ends are remembered.
#include "solver.hpp"

#include <algorithm>
#include <unordered_set>

namespace {

class Search {
public:
    explicit Search(const Graph& graph)
        : graph_(graph),
          unvisited_(graph.codes.size(), true),
          discovered_(graph.codes.size()),
          low_(graph.codes.size()),
          colour_(graph.codes.size()),
          dead_ends_(graph.codes.size()) {}

    std::optional<std::vector<int>> run(int start) {
        unvisited_[start] = false;
        route_ = {start};
        if (!extend(start)) return std::nullopt;
        return route_;
    }

private:
    // Bounds the memory used on very hard maps; the search stays correct.
    static constexpr std::size_t max_remembered = 1'000'000;

    bool extend(int here) {
        const int remaining = graph_.size() - static_cast<int>(route_.size());
        if (remaining == 0) return true;
        if (dead_ends_[here].contains(unvisited_) || !feasible(here, remaining)) return false;

        // Warnsdorff's rule: try the neighbour with the fewest ways onward first.
        std::vector<std::pair<int, int>> moves;
        for (int next : graph_.adjacent[here]) {
            if (!unvisited_[next]) continue;
            const auto onward = std::ranges::count_if(graph_.adjacent[next], [&](int n) { return unvisited_[n]; });
            moves.emplace_back(static_cast<int>(onward), next);
        }
        std::ranges::sort(moves);

        for (const auto& [onward, next] : moves) {
            unvisited_[next] = false;
            route_.push_back(next);
            if (extend(next)) return true;
            route_.pop_back();
            unvisited_[next] = true;
        }
        if (remembered_ < max_remembered) {
            dead_ends_[here].insert(unvisited_);
            ++remembered_;
        }
        return false;
    }

    // Necessary conditions for a path from `here` through all unvisited regions,
    // checked on the graph made of those regions and `here`:
    //   * it is connected;
    //   * its biconnected blocks form a chain with `here` at one end;
    //   * if it is two-colourable, the colours are balanced enough to alternate.
    bool feasible(int here, int remaining) {
        std::ranges::fill(discovered_, 0);
        time_ = 0;
        end_blocks_ = 0;
        balance_ = 0;
        branches_ = false;
        two_colourable_ = true;
        colour_[here] = 1;
        explore(here, here);

        if (time_ != remaining + 1 || branches_ || end_blocks_ != 1) return false;
        // An alternating path starting on colour +1 has a colour sum of 0 or 1.
        return !two_colourable_ || balance_ == 0 || balance_ == 1;
    }

    // Tarjan's articulation point search. Returns whether the subtree below v
    // (including the edges from v) contains the start of another block.
    bool explore(int v, int here) {
        discovered_[v] = low_[v] = ++time_;
        balance_ += colour_[v];
        int children_cut_off = 0;
        bool found_block = false;
        for (int w : graph_.adjacent[v]) {
            if (!unvisited_[w] && w != here) continue;
            if (discovered_[w] == 0) {
                colour_[w] = -colour_[v];
                const bool deeper = explore(w, here);
                found_block |= deeper;
                low_[v] = std::min(low_[v], low_[w]);
                if (low_[w] >= discovered_[v]) {  // v separates w's subtree
                    ++children_cut_off;
                    found_block = true;
                    if (!deeper) ++end_blocks_;
                }
            } else {
                low_[v] = std::min(low_[v], discovered_[w]);
                if (colour_[w] == colour_[v]) two_colourable_ = false;
            }
        }
        // Removing v would leave three or more pieces (two, if v is `here`).
        if (children_cut_off >= 2) branches_ = true;
        return found_block;
    }

    const Graph& graph_;
    std::vector<bool> unvisited_;
    std::vector<int> route_;

    // Working state for feasible().
    std::vector<int> discovered_, low_, colour_;
    int time_ = 0, end_blocks_ = 0, balance_ = 0;
    bool branches_ = false, two_colourable_ = true;

    // dead_ends_[v]: sets of unvisited regions that cannot be covered from v.
    std::vector<std::unordered_set<std::vector<bool>>> dead_ends_;
    std::size_t remembered_ = 0;
};

}  // namespace

std::optional<std::vector<int>> find_route(const Graph& graph, int start) {
    if (start < 0 || start >= graph.size()) return std::nullopt;
    return Search(graph).run(start);
}
