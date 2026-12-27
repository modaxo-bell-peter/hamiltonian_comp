// Finds a Hamiltonian path from a given start vertex.  Knows nothing about files.
#pragma once

#include <cstdint>
#include <optional>
#include <vector>

namespace tour {

using Graph = std::vector<std::vector<int>>;  // undirected adjacency lists

inline constexpr int max_vertices = 512;

struct SolveOptions {
    int threads = 1;
    // With threads > 1, one thread first searches this many nodes, because
    // starting workers costs far more than solving an easy map.
    std::uint64_t serial_probe = 2000;
};

// A path starting at `start` visiting every vertex exactly once, or nullopt if
// there is none.  Throws std::invalid_argument on a bad start or graph size.
std::optional<std::vector<int>> find_route(const Graph& graph, int start,
                                           const SolveOptions& options = {});

}  // namespace tour
