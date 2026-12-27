// Finding a route that visits every region exactly once (a Hamiltonian path).
#pragma once

#include <optional>
#include <string>
#include <string_view>
#include <vector>

struct Graph {
    std::vector<std::string> codes;
    std::vector<std::vector<int>> adjacent;  // symmetric; indices into codes

    int size() const { return static_cast<int>(codes.size()); }

    // Index of a region, or -1 if there is no such region.
    int find(std::string_view code) const {
        for (int i = 0; i < size(); ++i) {
            if (codes[i] == code) return i;
        }
        return -1;
    }
};

// A route from start through every region of the graph, or nullopt if none
// exists. The search is exhaustive, so nullopt is a proof that there is none.
std::optional<std::vector<int>> find_route(const Graph& graph, int start);
