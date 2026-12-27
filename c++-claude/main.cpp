#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <iostream>
#include <ranges>

#include "loader.hpp"

namespace {

constexpr const char* usage =
    "usage: run.sh [--start CODE] [--regions CODE,CODE,...] [--map FILE]\n"
    "  --start    region the route begins at (default: wdc)\n"
    "  --regions  visit only these regions (default: all in the map)\n"
    "  --map      states file (default: states.json beside run.sh)\n";

struct Options {
    std::string start = "wdc";
    std::vector<std::string> regions;
    std::filesystem::path map;
};

}  // namespace

int main(int argc, char** argv) {
    Options options;
    // The binary lives in build/, one level below the default map.
    options.map = std::filesystem::path(argv[0]).parent_path() / ".." / "states.json";

    for (int i = 1; i < argc; ++i) {
        const std::string_view flag = argv[i];
        if (flag == "--help") {
            std::cout << usage;
            return 0;
        }
        if ((flag != "--start" && flag != "--regions" && flag != "--map") || i + 1 >= argc) {
            std::cerr << usage;
            return 2;
        }
        const std::string_view value = argv[++i];
        if (flag == "--start") {
            options.start = value;
        } else if (flag == "--map") {
            options.map = value;
        } else {
            options.regions.clear();
            for (auto part : value | std::views::split(',')) options.regions.emplace_back(part.begin(), part.end());
            if (options.regions.empty()) options.regions.emplace_back();  // reported as unknown
        }
    }

    try {
        Graph graph = load_graph(options.map);
        if (!options.regions.empty()) graph = subgraph(graph, options.regions);
        const int start = graph.find(options.start);
        if (start < 0) throw LoadError("start region \"" + options.start + "\" is not among the regions");

        std::optional<std::vector<int>> route;
        std::array<double, 10> times{};
        for (double& time : times) {
            const auto begin = std::chrono::steady_clock::now();
            route = find_route(graph, start);
            const auto end = std::chrono::steady_clock::now();
            time = std::chrono::duration<double, std::milli>(end - begin).count();
        }
        std::ranges::sort(times);

        if (route) {
            const char* separator = "";
            for (int region : *route) {
                std::cout << separator << graph.codes[region];
                separator = "->";
            }
            std::cout << '\n';
        } else {
            std::cout << "No route exists\n";
        }
        std::cout.flush();
        std::printf("Median time: %.2f ms\n", (times[4] + times[5]) / 2);
    } catch (const LoadError& error) {
        std::cerr << "error: " << error.what() << '\n';
        return 1;
    }
}
