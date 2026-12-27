// Unit tests for the loader and the route finder.  Argument: path to states.json.
#include <algorithm>
#include <cstdio>
#include <print>
#include <random>
#include <set>
#include <string>
#include <vector>

#include "loader.hpp"
#include "solver.hpp"

namespace {

int failures = 0;

#define CHECK(condition) check((condition), #condition, __LINE__)
void check(bool ok, const char* what, int line) {
    if (ok) return;
    std::println(stderr, "tests.cpp:{}: failed: {}", line, what);
    ++failures;
}

bool valid_route(const tour::Graph& graph, int start, const std::vector<int>& route) {
    if (route.size() != graph.size() || route.front() != start) return false;
    if (std::set<int>(route.begin(), route.end()).size() != graph.size()) return false;
    for (std::size_t i = 1; i < route.size(); ++i)
        if (!std::ranges::contains(graph[route[i - 1]], route[i])) return false;
    return true;
}

// Plain unpruned backtracking, obviously correct, to check answers against.
bool brute_force(const tour::Graph& graph, int at, std::vector<bool>& visited, std::size_t left) {
    if (left == 0) return true;
    for (int v : graph[at]) {
        if (visited[v]) continue;
        visited[v] = true;
        const bool found = brute_force(graph, v, visited, left - 1);
        visited[v] = false;
        if (found) return true;
    }
    return false;
}

void add_edge(tour::Graph& g, int a, int b) {
    g[a].push_back(b);
    g[b].push_back(a);
}

// serial_probe = 0 forces the multi-threaded code even on tiny graphs.
const std::vector<tour::SolveOptions> modes{{1}, {4, 0}, {4, 10}, {8}};

// Solves in every mode and checks existence and validity.
void expect(const tour::Graph& graph, int start, bool exists) {
    for (const auto& mode : modes) {
        const auto route = tour::find_route(graph, start, mode);
        CHECK(route.has_value() == exists);
        if (route) CHECK(valid_route(graph, start, *route));
    }
}

void random_graphs_agree_with_brute_force() {
    std::mt19937 random(12345);
    for (int trial = 0; trial < 1500; ++trial) {
        const int n = 1 + static_cast<int>(random() % 11);
        const unsigned percent = 10 + random() % 60;
        tour::Graph g(n);
        for (int a = 0; a < n; ++a)
            for (int b = a + 1; b < n; ++b)
                if (random() % 100 < percent) add_edge(g, a, b);
        const int start = static_cast<int>(random() % n);
        std::vector<bool> visited(n);
        visited[start] = true;
        expect(g, start, brute_force(g, start, visited, n - 1));
    }
}

tour::Graph grid(int rows, int columns) {
    tour::Graph g(rows * columns);
    for (int r = 0; r < rows; ++r)
        for (int c = 0; c < columns; ++c) {
            if (c + 1 < columns) add_edge(g, r * columns + c, r * columns + c + 1);
            if (r + 1 < rows) add_edge(g, r * columns + c, (r + 1) * columns + c);
        }
    return g;
}

void special_shapes() {
    expect({{}}, 0, true);           // a single region
    expect({{}, {}}, 0, false);      // two islands
    expect(grid(1, 5), 0, true);     // a line from its end
    expect(grid(1, 5), 2, false);    // a line from its middle
    expect(grid(5, 5), 0, true);
    expect(grid(5, 5), 1, false);    // wrong colour on an odd grid
    expect(grid(6, 6), 7, true);
}

// Sizes either side of each bit-set width.
void large_graphs() {
    for (int n : {63, 64, 65, 128, 129, 257, 512}) {
        expect(grid(1, n), 0, true);
        expect(grid(1, n), n / 2, false);
    }
    expect(grid(10, 13), 0, true);
}

template <class F>
bool throws(F&& f) {
    try {
        f();
    } catch (const std::exception&) {
        return true;
    }
    return false;
}

void solver_rejects_bad_input() {
    CHECK(throws([] { tour::find_route({}, 0); }));
    CHECK(throws([] { tour::find_route({{}}, 1); }));
    CHECK(throws([] { tour::find_route({{}}, -1); }));
    CHECK(throws([] { tour::find_route(tour::Graph(513), 0); }));
}

void loader_reads_and_validates() {
    const auto map = tour::parse_map(
        R"({"states": {"a": {"name": "A \u00e9\ud83d\ude00", "borders": ["b"]},
                       "b": {"name": "B", "borders": ["a"], "extra": [1.5e2, true, null]}}})");
    CHECK(map.regions.size() == 2);
    CHECK(map.regions[0].name == "A \xc3\xa9\xf0\x9f\x98\x80");
    CHECK(map.index_of("b") == 1);
    CHECK(map.index_of("z") == -1);
    CHECK(map.regions[0].borders == std::vector<int>{1});

    for (const char* bad : {
             "", "{", "[]", "{}", R"({"states": {}})", R"({"states": []})",
             R"({"states": {"a": {"borders": []}}})",
             R"({"states": {"a": {"name": "A"}}})",
             R"({"states": {"a": {"name": 1, "borders": []}}})",
             R"({"states": {"a": {"name": "A", "borders": "b"}}})",
             R"({"states": {"a": {"name": "A", "borders": ["z"]}}})",
             R"({"states": {"a": {"name": "A", "borders": ["a"]}}})",
             R"({"states": {"a": {"name": "A", "borders": []}, "a": {"name": "A", "borders": []}}})",
             R"({"states": {"a": {"name": "A", "borders": ["b"]}, "b": {"name": "B", "borders": []}}})",
             R"({"states": {"a": {"name": "A", "borders": ["b", "b"]}, "b": {"name": "B", "borders": ["a"]}}})",
             R"({"states": {"a": {"name": "A", "borders": [],}}})",
             R"({"states": {"a": {"name": "A", "borders": []}}} x)",
         }) {
        const bool rejected = throws([&] { tour::parse_map(bad); });
        if (!rejected) std::println(stderr, "accepted: {}", bad);
        CHECK(rejected);
    }
    CHECK(throws([] { tour::parse_map(std::string(100000, '[')); }));
    CHECK(throws([] { tour::load_map("no/such/file.json"); }));
}

tour::Graph graph_of(const tour::Map& map) {
    tour::Graph g;
    for (const auto& region : map.regions) g.push_back(region.borders);
    return g;
}

void supplied_map(const std::string& path) {
    const auto map = tour::load_map(path);
    CHECK(map.regions.size() == 49);
    const auto graph = graph_of(map);
    expect(graph, map.index_of("wdc"), true);

    // Every start: all modes must agree, and any route must be valid.
    for (int start = 0; start < static_cast<int>(graph.size()); ++start)
        expect(graph, start, tour::find_route(graph, start).has_value());
    // Maine has one neighbour, so a route from its neighbour would strand it.
    expect(graph, map.index_of("nh"), false);

    const auto new_england = tour::restrict_to(map, {"ny", "vt", "nh", "me", "ma", "ri", "ct"});
    expect(graph_of(new_england), new_england.index_of("ny"), true);
    const auto apart = tour::restrict_to(map, {"wdc", "md", "ca"});
    expect(graph_of(apart), 0, false);

    CHECK(throws([&] { tour::restrict_to(map, {}); }));
    CHECK(throws([&] { tour::restrict_to(map, {"wdc", "zz"}); }));
    CHECK(throws([&] { tour::restrict_to(map, {"wdc", "wdc"}); }));
}

}  // namespace

int main(int argc, char** argv) {
    loader_reads_and_validates();
    solver_rejects_bad_input();
    special_shapes();
    large_graphs();
    random_graphs_agree_with_brute_force();
    supplied_map(argc > 1 ? argv[1] : "states.json");
    if (failures) {
        std::println(stderr, "{} check(s) failed", failures);
        return 1;
    }
    std::println("All unit tests passed");
}
