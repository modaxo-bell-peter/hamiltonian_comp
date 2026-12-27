package main

import (
	"math/rand"
	"slices"
	"testing"
	"time"
)

// checkRoute verifies the four conditions of the task.
func checkRoute(t *testing.T, adj [][]int, start int, route []int) {
	t.Helper()
	if len(route) != len(adj) || route[0] != start {
		t.Fatalf("route %v: want %d regions starting at %d", route, len(adj), start)
	}
	seen := make([]bool, len(adj))
	for i, v := range route {
		if seen[v] {
			t.Fatalf("route %v visits %d twice", route, v)
		}
		seen[v] = true
		if i > 0 && !slices.Contains(adj[route[i-1]], v) {
			t.Fatalf("route %v: %d and %d do not border", route, route[i-1], v)
		}
	}
}

// bruteForce is an unpruned search used as an independent reference.
func bruteForce(adj [][]int, v, left int, seen []bool) bool {
	if left == 1 {
		return true
	}
	seen[v] = true
	defer func() { seen[v] = false }()
	for _, u := range adj[v] {
		if !seen[u] && bruteForce(adj, u, left-1, seen) {
			return true
		}
	}
	return false
}

// The pruning must never reject a graph that has a route.
func TestAgreesWithBruteForce(t *testing.T) {
	r := rand.New(rand.NewSource(1))
	var yes, no int
	for range 20000 {
		n := 1 + r.Intn(9)
		p := r.Float64()
		adj := make([][]int, n)
		for a := range n {
			for b := a + 1; b < n; b++ {
				if r.Float64() < p {
					adj[a] = append(adj[a], b)
					adj[b] = append(adj[b], a)
				}
			}
		}
		start := r.Intn(n)
		want := bruteForce(adj, start, n, make([]bool, n))
		route, got := FindRoute(adj, start)
		if got != want {
			t.Fatalf("adj %v start %d: got %v, want %v", adj, start, got, want)
		}
		if got {
			yes++
			checkRoute(t, adj, start, route)
		} else {
			no++
		}
	}
	if yes < 1000 || no < 1000 {
		t.Errorf("unbalanced sample: %d with a route, %d without", yes, no)
	}
}

// timedFind fails the test if the search is unreasonably slow.
func timedFind(t *testing.T, m *Map, start int) ([]int, bool) {
	t.Helper()
	began := time.Now()
	route, ok := FindRoute(m.Adj, start)
	if d := time.Since(began); d > 5*time.Second {
		t.Errorf("start %s, regions %v took %v", m.Codes[start], m.Codes, d)
	}
	if ok {
		checkRoute(t, m.Adj, start, route)
	}
	return route, ok
}

func loadStates(t *testing.T) *Map {
	t.Helper()
	m, err := Load("states.json")
	if err != nil {
		t.Fatal(err)
	}
	return m
}

func TestEveryStart(t *testing.T) {
	m := loadStates(t)
	for start, code := range m.Codes {
		_, ok := timedFind(t, m, start)
		switch {
		case code == "wdc" || code == "me":
			if !ok {
				t.Errorf("no route from %s", code)
			}
		case code == "nh":
			// Leaving New Hampshire either strands Maine or ends there.
			if ok {
				t.Errorf("impossible route from %s", code)
			}
		}
	}
}

func TestRandomRegionLists(t *testing.T) {
	m := loadStates(t)
	r := rand.New(rand.NewSource(2))
	for range 3000 {
		keep := r.Perm(len(m.Codes))[:len(m.Codes)-r.Intn(20)]
		codes := make([]string, len(keep))
		for i, v := range keep {
			codes[i] = m.Codes[v]
		}
		sub, err := restrict(m, codes)
		if err != nil {
			t.Fatal(err)
		}
		timedFind(t, sub, r.Intn(len(sub.Codes)))
	}
}

func BenchmarkFindRoute(b *testing.B) {
	m, err := Load("states.json")
	if err != nil {
		b.Fatal(err)
	}
	wdc, _ := m.Index("wdc")
	for b.Loop() {
		FindRoute(m.Adj, wdc)
	}
}
