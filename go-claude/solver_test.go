package main

import (
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"
)

var threadCounts = []int{1, 2, 8}

func realMap(t testing.TB) *Graph {
	t.Helper()
	g, err := LoadFile("states.json")
	if err != nil {
		t.Fatal(err)
	}
	return g
}

// checkRoute verifies the four conditions of the task without using the solver.
func checkRoute(t *testing.T, adj [][]int, start int, route []int) {
	t.Helper()
	if len(route) != len(adj) || route[0] != start {
		t.Fatalf("route %v: want %d vertices starting at %d", route, len(adj), start)
	}
	seen := make([]bool, len(adj))
	for i, v := range route {
		if seen[v] {
			t.Fatalf("route %v visits %d twice", route, v)
		}
		seen[v] = true
		if i > 0 && !slices.Contains(adj[route[i-1]], v) {
			t.Fatalf("route %v: %d and %d do not share a border", route, route[i-1], v)
		}
	}
}

// bruteForce is an unpruned search, used as a reference on small graphs.
func bruteForce(adj [][]int, v int, seen []bool, left int) bool {
	if left == 1 {
		return true
	}
	seen[v] = true
	defer func() { seen[v] = false }()
	for _, w := range adj[v] {
		if !seen[w] && bruteForce(adj, w, seen, left-1) {
			return true
		}
	}
	return false
}

func makeGraph(n int, edges [][2]int) *Graph {
	g := &Graph{Codes: make([]string, n), Adj: make([][]int, n)}
	for _, e := range edges {
		g.Adj[e[0]] = append(g.Adj[e[0]], e[1])
		g.Adj[e[1]] = append(g.Adj[e[1]], e[0])
	}
	return g
}

func TestSmallGraphs(t *testing.T) {
	cases := []struct {
		name  string
		n     int
		edges [][2]int
		start int
		want  bool
	}{
		{"single region", 1, nil, 0, true},
		{"two apart", 2, nil, 0, false},
		{"line from end", 3, [][2]int{{0, 1}, {1, 2}}, 0, true},
		{"line from middle", 3, [][2]int{{0, 1}, {1, 2}}, 1, false},
		{"star", 4, [][2]int{{0, 1}, {0, 2}, {0, 3}}, 1, false},
		{"unreachable part", 4, [][2]int{{0, 1}, {2, 3}}, 0, false},
		// A triangle with a tail on each of two corners, started at the third.
		{"two dead ends", 5, [][2]int{{0, 1}, {1, 2}, {0, 2}, {1, 3}, {2, 4}}, 0, false},
		{"cycle", 4, [][2]int{{0, 1}, {1, 2}, {2, 3}, {3, 0}}, 2, true},
	}
	for _, c := range cases {
		for _, threads := range threadCounts {
			t.Run(fmt.Sprintf("%s/%d", c.name, threads), func(t *testing.T) {
				g := makeGraph(c.n, c.edges)
				route, ok := FindRoute(g, c.start, threads)
				if ok != c.want {
					t.Fatalf("found=%v, want %v", ok, c.want)
				}
				if ok {
					checkRoute(t, g.Adj, c.start, route)
				}
			})
		}
	}
}

// Pruning must never discard a graph that has a route.
func TestAgainstBruteForce(t *testing.T) {
	r := rand.New(rand.NewPCG(1, 2))
	for trial := range 4000 {
		n := 2 + r.IntN(9)
		density := 0.15 + 0.5*r.Float64()
		var edges [][2]int
		for a := range n {
			for b := a + 1; b < n; b++ {
				if r.Float64() < density {
					edges = append(edges, [2]int{a, b})
				}
			}
		}
		g := makeGraph(n, edges)
		start := r.IntN(n)
		want := bruteForce(g.Adj, start, make([]bool, n), n)
		for _, threads := range threadCounts {
			route, ok := FindRoute(g, start, threads)
			if ok != want {
				t.Fatalf("trial %d, threads %d: found=%v, want %v (start %d, edges %v)",
					trial, threads, ok, want, start, edges)
			}
			if ok {
				checkRoute(t, g.Adj, start, route)
			}
		}
	}
}

func TestFromDistrictOfColumbia(t *testing.T) {
	g := realMap(t)
	start, _ := g.Index("wdc")
	for _, threads := range threadCounts {
		route, ok := FindRoute(g, start, threads)
		if !ok {
			t.Fatalf("threads %d: no route", threads)
		}
		checkRoute(t, g.Adj, start, route)
		if end := g.Codes[route[len(route)-1]]; end != "me" {
			t.Errorf("ends at %s; Maine has one neighbour so must be last", end)
		}
	}
}

// Every possible start must give either a valid route or a definite "no", and
// all thread counts must agree on which.
func TestEveryStart(t *testing.T) {
	g := realMap(t)
	for start, code := range g.Codes {
		_, want := FindRoute(g, start, 1)
		for _, threads := range threadCounts {
			route, ok := FindRoute(g, start, threads)
			if ok != want {
				t.Fatalf("%s, threads %d: found=%v, single-threaded=%v", code, threads, ok, want)
			}
			if ok {
				checkRoute(t, g.Adj, start, route)
			}
		}
	}
}

// Subsets of the real map small enough to compare with brute force.
func TestRegionSubsets(t *testing.T) {
	g := realMap(t)
	r := rand.New(rand.NewPCG(3, 4))
	for range 1000 {
		var codes []string
		for _, v := range r.Perm(len(g.Codes))[:2+r.IntN(48)] {
			codes = append(codes, g.Codes[v])
		}
		sub, err := g.Subset(codes)
		if err != nil {
			t.Fatal(err)
		}
		start := r.IntN(len(codes))
		for _, threads := range threadCounts {
			route, ok := FindRoute(sub, start, threads)
			if ok {
				checkRoute(t, sub.Adj, start, route)
			}
			if len(codes) <= 14 && ok != bruteForce(sub.Adj, start, make([]bool, len(codes)), len(codes)) {
				t.Fatalf("%v from %s: wrong answer %v", codes, sub.Codes[start], ok)
			}
		}
	}
}

// The search is not limited to 64 regions.
func TestLargeGrid(t *testing.T) {
	const side = 12
	var edges [][2]int
	for i := range side * side {
		if i%side < side-1 {
			edges = append(edges, [2]int{i, i + 1})
		}
		if i+side < side*side {
			edges = append(edges, [2]int{i, i + side})
		}
	}
	g := makeGraph(side*side, edges)
	for _, threads := range threadCounts {
		route, ok := FindRoute(g, 0, threads)
		if !ok {
			t.Fatal("no route on a grid")
		}
		checkRoute(t, g.Adj, 0, route)
	}
}

func BenchmarkFindRoute(b *testing.B) {
	g := realMap(b)
	start, _ := g.Index("wdc")
	for _, threads := range []int{1, 8} {
		b.Run(fmt.Sprintf("threads=%d", threads), func(b *testing.B) {
			for b.Loop() {
				FindRoute(g, start, threads)
			}
		})
	}
}
