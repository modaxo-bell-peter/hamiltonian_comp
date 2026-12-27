// Reading and validating the map.  Knows nothing about route finding.
#pragma once

#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace tour {

struct Region {
    std::string code;
    std::string name;
    std::vector<int> borders;  // indices into Map::regions
};

struct Map {
    std::vector<Region> regions;  // in file order

    // Index of the region with this code, or -1.
    int index_of(std::string_view code) const;
};

struct LoadError : std::runtime_error {
    using std::runtime_error::runtime_error;
};

// Both throw LoadError if the input is unreadable, malformed or inconsistent.
Map parse_map(std::string_view json);
Map load_map(const std::string& path);

// The sub-map made of the listed regions and the borders among them.
// Throws LoadError on an empty list, an unknown code or a repeated code.
Map restrict_to(const Map& map, const std::vector<std::string>& codes);

}  // namespace tour
