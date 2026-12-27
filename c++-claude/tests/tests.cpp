// Unit tests for the loader and the route finder.
// Usage: tests path/to/states.json
#include <algorithm>
#include <chrono>
#include <iostream>
#include <random>

#include "loader.hpp"

namespace {

int failures = 0;

#define CHECK(condition)                                                              \
    do {                                                                              \
        if (!(condition)) {                                                           \
            std::cerr << __FILE__ << ':' << __LINE__ << ": failed: " #condition "\n"; \
            ++failures;                                                               \
        }                                                                             \
    } while (false)

// An independent check of the four conditions of the task.
bool valid_route(const Graph& graph, int start, const std::vector<int>& route) {
    if (static_cast<int>(route.size()) != graph.size() || route.front() != start) return false;
    std::vector<bool> seen(graph.codes.size());
    for (std::size_t i = 0; i < route.size(); ++i) {
        if (seen[route[i]]) return false;
        seen[route[i]] = true;
        if (i > 0 && std::ranges::find(graph.adjacent[route[i - 1]], route[i]) == graph.adjacent[route[i - 1]].end()) {
            return false;
        }
    }
    return true;
}

// Plain backtracking with no pruning: slow, but obviously correct.
bool brute_force(const Graph& graph, int here, std::vector<bool>& seen, int count) {
    if (count == graph.size()) return true;
    for (int next : graph.adjacent[here]) {
        if (seen[next]) continue;
        seen[next] = true;
        const bool found = brute_force(graph, next, seen, count + 1);
        seen[next] = false;
        if (found) return true;
    }
    return false;
}

Graph make_graph(int size, const std::vector<std::pair<int, int>>& edges) {
    Graph graph;
    graph.adjacent.resize(size);
    for (int i = 0; i < size; ++i) graph.codes.push_back("r" + std::to_string(i));
    for (auto [a, b] : edges) {
        graph.adjacent[a].push_back(b);
        graph.adjacent[b].push_back(a);
    }
    return graph;
}

Graph grid(int width, int height) {
    std::vector<std::pair<int, int>> edges;
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            if (x + 1 < width) edges.emplace_back(y * width + x, y * width + x + 1);
            if (y + 1 < height) edges.emplace_back(y * width + x, (y + 1) * width + x);
        }
    }
    return make_graph(width * height, edges);
}

bool solvable(const Graph& graph, int start) {
    const auto route = find_route(graph, start);
    if (route) CHECK(valid_route(graph, start, *route));
    return route.has_value();
}

bool rejects(std::string_view json) {
    try {
        parse_graph(json);
    } catch (const LoadError&) {
        return true;
    }
    return false;
}

void test_loader(const Graph& usa) {
    CHECK(usa.size() == 49);
    CHECK(usa.find("wdc") >= 0);
    CHECK(usa.find("zz") == -1);

    const Graph small = parse_graph(
        R"({"version": [1.5e1, true, null], "states": {
            "a": {"name": "\u00c9 \ud83d\ude00 \"x\"", "borders": ["b"]},
            "b": {"name": "B", "borders": ["a"]}}})");
    CHECK((small.codes == std::vector<std::string>{"a", "b"}));
    CHECK((small.adjacent == std::vector<std::vector<int>>{{1}, {0}}));

    CHECK(rejects(""));
    CHECK(rejects("{"));
    CHECK(rejects("[]"));
    CHECK(rejects("{}"));
    CHECK(rejects(R"({"states": {}} x)"));
    CHECK(rejects(R"({"states": []})"));
    CHECK(rejects(std::string(100000, '[')));
    CHECK(rejects(R"({"states": {"a": {"borders": []}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": "A"}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": 1, "borders": []}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": "A", "borders": [1]}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": "A", "borders": ["a"]}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": "A", "borders": ["b"]}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": "A", "borders": ["b"]}, "b": {"name": "B", "borders": []}}})"));
    CHECK(rejects(
        R"({"states": {"a": {"name": "A", "borders": ["b", "b"]}, "b": {"name": "B", "borders": ["a"]}}})"));
    CHECK(rejects(R"({"states": {"a": {"name": "A", "borders": []}, "a": {"name": "A", "borders": []}}})"));

    bool threw = false;
    try {
        load_graph("/no/such/file");
    } catch (const LoadError&) {
        threw = true;
    }
    CHECK(threw);
}

void test_subgraph(const Graph& usa) {
    const Graph part = subgraph(usa, {"wdc", "md", "va", "de"});
    CHECK(part.size() == 4);
    CHECK(solvable(part, part.find("wdc")));
    CHECK(!solvable(subgraph(usa, {"wdc", "ca"}), 0));

    for (const auto& codes : {std::vector<std::string>{"nowhere"}, std::vector<std::string>{"md", "md"}}) {
        bool threw = false;
        try {
            subgraph(usa, codes);
        } catch (const LoadError&) {
            threw = true;
        }
        CHECK(threw);
    }
}

void test_shapes() {
    CHECK(solvable(make_graph(1, {}), 0));
    CHECK(!solvable(make_graph(2, {}), 0));
    CHECK(!solvable(make_graph(3, {{0, 1}}), 0));
    CHECK(!find_route(make_graph(1, {}), -1));
    CHECK(!find_route(make_graph(1, {}), 1));

    const Graph line = make_graph(4, {{0, 1}, {1, 2}, {2, 3}});
    CHECK(solvable(line, 0));
    CHECK(!solvable(line, 1));
    CHECK(!solvable(make_graph(4, {{0, 1}, {0, 2}, {0, 3}}), 1));

    // More than 64 regions; on an odd grid only one colour can start a route.
    CHECK(solvable(grid(12, 12), 0));
    CHECK(solvable(grid(9, 9), 0));
    CHECK(!solvable(grid(9, 9), 1));
}

// Every answer, positive or negative, must agree with brute force.
void test_against_brute_force() {
    std::mt19937 random(12345);
    for (int trial = 0; trial < 3000; ++trial) {
        const int size = 1 + static_cast<int>(random() % 10);
        const unsigned percent = 10 + random() % 70;
        std::vector<std::pair<int, int>> edges;
        for (int a = 0; a < size; ++a) {
            for (int b = a + 1; b < size; ++b) {
                if (random() % 100 < percent) edges.emplace_back(a, b);
            }
        }
        const Graph graph = make_graph(size, edges);
        for (int start = 0; start < size; ++start) {
            std::vector<bool> seen(size);
            seen[start] = true;
            CHECK(solvable(graph, start) == brute_force(graph, start, seen, 1));
        }
    }
}

void test_usa(const Graph& usa) {
    CHECK(solvable(usa, usa.find("wdc")));
    // Maine has a single neighbour, so a route from elsewhere must end there.
    CHECK(!solvable(subgraph(usa, {"me", "nh", "vt", "ma", "ri"}), 1));

    // Any start and any list of regions must be answered promptly.
    const auto begin = std::chrono::steady_clock::now();
    for (int start = 0; start < usa.size(); ++start) solvable(usa, start);
    std::mt19937 random(67890);
    for (int trial = 0; trial < 2000; ++trial) {
        std::vector<std::string> codes = usa.codes;
        std::ranges::shuffle(codes, random);
        codes.resize(codes.size() - random() % 12);
        solvable(subgraph(usa, codes), 0);
    }
    CHECK(std::chrono::steady_clock::now() - begin < std::chrono::seconds(30));
}

}  // namespace

int main(int argc, char** argv) {
    if (argc != 2) {
        std::cerr << "usage: tests states.json\n";
        return 2;
    }
    const Graph usa = load_graph(argv[1]);
    test_loader(usa);
    test_subgraph(usa);
    test_shapes();
    test_against_brute_force();
    test_usa(usa);
    std::cout << (failures == 0 ? "All unit tests passed\n" : "UNIT TESTS FAILED\n");
    return failures == 0 ? 0 : 1;
}
