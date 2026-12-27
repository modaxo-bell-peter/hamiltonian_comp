// Reading and validating the map file.
#pragma once

#include <filesystem>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

#include "solver.hpp"

struct LoadError : std::runtime_error {
    using std::runtime_error::runtime_error;
};

// Parses the contents of a states file. Throws LoadError if the JSON is
// malformed or does not describe a consistent map.
Graph parse_graph(std::string_view json);

// As parse_graph, reading from a file.
Graph load_graph(const std::filesystem::path& path);

// The part of the map made up of the given regions and the borders among them.
// Throws LoadError on an unknown or repeated code.
Graph subgraph(const Graph& graph, const std::vector<std::string>& codes);
