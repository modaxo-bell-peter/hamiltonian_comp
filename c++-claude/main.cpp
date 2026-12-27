#include <algorithm>
#include <array>
#include <charconv>
#include <chrono>
#include <cstdio>
#include <print>
#include <string>
#include <string_view>
#include <vector>

#include "loader.hpp"
#include "solver.hpp"

namespace {

constexpr int runs = 10;
constexpr int max_threads = 1024;

struct Arguments {
    std::string data = "states.json";
    std::string start = "wdc";
    std::vector<std::string> regions;
    bool restricted = false;
    int threads = 1;
};

constexpr std::string_view usage =
    "usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--data FILE]";

std::vector<std::string> split_codes(std::string_view list) {
    std::vector<std::string> out;
    while (!list.empty()) {
        const auto comma = list.find(',');
        out.emplace_back(list.substr(0, comma));
        list.remove_prefix(comma == list.npos ? list.size() : comma + 1);
    }
    return out;
}

Arguments parse_arguments(int argc, char** argv) {
    Arguments args;
    for (int i = 1; i < argc; i += 2) {
        const std::string_view flag = argv[i];
        if (i + 1 >= argc) throw std::invalid_argument(std::string(usage));
        const std::string_view value = argv[i + 1];
        if (flag == "--data") {
            args.data = value;
        } else if (flag == "--start") {
            args.start = value;
        } else if (flag == "--regions") {
            args.regions = split_codes(value);
            args.restricted = true;
        } else if (flag == "--threads") {
            const auto [end, error] =
                std::from_chars(value.data(), value.data() + value.size(), args.threads);
            if (error != std::errc{} || end != value.data() + value.size() || args.threads < 1 ||
                args.threads > max_threads)
                throw std::invalid_argument("--threads needs a whole number from 1 to 1024");
        } else {
            throw std::invalid_argument(std::string(usage));
        }
    }
    return args;
}

}  // namespace

int main(int argc, char** argv) try {
    const Arguments args = parse_arguments(argc, argv);
    tour::Map map = tour::load_map(args.data);
    if (args.restricted) map = tour::restrict_to(map, args.regions);
    const int start = map.index_of(args.start);
    if (start < 0)
        throw std::invalid_argument("start region \"" + args.start + "\" is not among the regions");

    tour::Graph graph;
    for (const auto& region : map.regions) graph.push_back(region.borders);

    std::optional<std::vector<int>> route;
    std::array<double, runs> times{};
    for (double& ms : times) {
        const auto begin = std::chrono::steady_clock::now();
        route = tour::find_route(graph, start, {.threads = args.threads});
        const std::chrono::duration<double, std::milli> took =
            std::chrono::steady_clock::now() - begin;
        ms = took.count();
    }

    if (route) {
        std::string line;
        for (int v : *route) {
            if (!line.empty()) line += "->";
            line += map.regions[v].code;
        }
        std::println("{}", line);
    } else {
        std::println("No route exists");
    }
    std::ranges::sort(times);
    std::println("Median time: {:.2f} ms", (times[runs / 2 - 1] + times[runs / 2]) / 2);
} catch (const std::exception& error) {
    std::println(stderr, "error: {}", error.what());
    return 2;
}
