package main

import (
	"slices"
	"sync"
	"sync/atomic"
)

// The route finder is a depth-first backtracking search for a Hamiltonian path,
// pruned by looking at the block structure of what is left to visit.

// tasksPerThread is how many pieces the search is cut into for each worker, so
// that a worker finishing early has more to take.
const tasksPerThread = 16

// searcher holds the mutable state of one goroutine's search.
type searcher struct {
	adj     [][]int
	visited []bool
	path    []int
	stop    *atomic.Bool // set when another worker has found a route

	// Scratch space for feasible.
	disc, low []int
	clock     int

	// Candidate moves, one reusable buffer per depth.
	moves [][]move
}

type move struct{ to, onward int }

func newSearcher(adj [][]int, prefix []int, stop *atomic.Bool) *searcher {
	n := len(adj)
	s := &searcher{
		adj: adj, stop: stop,
		visited: make([]bool, n),
		path:    make([]int, 0, n),
		disc:    make([]int, n),
		low:     make([]int, n),
		moves:   make([][]move, n),
	}
	for _, v := range prefix {
		s.visited[v] = true
		s.path = append(s.path, v)
	}
	return s
}

// feasible applies a necessary condition for the path to be completed. Take the
// graph made of the current vertex and all unvisited vertices. A Hamiltonian
// path from the current vertex can exist only if that graph is connected and its
// blocks (biconnected components) form a single chain with the current vertex
// inside an end block, not joining two blocks. This also rules out unreachable
// regions and having two or more dead ends.
func (s *searcher) feasible() bool {
	remaining := len(s.adj) - len(s.path)
	if remaining == 0 {
		return true
	}
	clear(s.disc)
	root := s.path[len(s.path)-1]
	s.clock = 1
	s.disc[root] = 1

	// The root must have exactly one child in the depth-first tree.
	for _, w := range s.adj[root] {
		if !s.visited[w] {
			_, ok := s.dfs(w)
			return ok && s.clock == remaining+1
		}
	}
	return false
}

// dfs is Tarjan's low-link search. chain reports whether the subtree under v
// contains a cut; ok is false if the cuts cannot lie on a single chain.
func (s *searcher) dfs(v int) (chain, ok bool) {
	s.clock++
	s.disc[v], s.low[v] = s.clock, s.clock
	root := s.path[len(s.path)-1]
	branches := 0
	for _, w := range s.adj[v] {
		if s.visited[w] && w != root {
			continue
		}
		if s.disc[w] != 0 {
			s.low[v] = min(s.low[v], s.disc[w])
			continue
		}
		below, ok := s.dfs(w)
		if !ok {
			return false, false
		}
		s.low[v] = min(s.low[v], s.low[w])
		if below || s.low[w] >= s.disc[v] { // v cuts off w's subtree
			if branches++; branches > 1 {
				return false, false
			}
		}
	}
	return branches == 1, true
}

// candidates lists the unvisited neighbours of the current vertex, those with
// the fewest ways onward first (Warnsdorff's rule).
func (s *searcher) candidates() []move {
	depth := len(s.path) - 1
	out := s.moves[depth][:0]
	for _, w := range s.adj[s.path[depth]] {
		if s.visited[w] {
			continue
		}
		onward := 0
		for _, x := range s.adj[w] {
			if !s.visited[x] {
				onward++
			}
		}
		out = append(out, move{w, onward})
	}
	slices.SortStableFunc(out, func(a, b move) int { return a.onward - b.onward })
	s.moves[depth] = out
	return out
}

func (s *searcher) push(v int) {
	s.visited[v] = true
	s.path = append(s.path, v)
}

func (s *searcher) pop() {
	s.visited[s.path[len(s.path)-1]] = false
	s.path = s.path[:len(s.path)-1]
}

// search extends the path to cover every vertex. On success it returns true and
// leaves the route in s.path.
func (s *searcher) search() bool {
	if len(s.path) == len(s.adj) {
		return true
	}
	if s.stop.Load() || !s.feasible() {
		return false
	}
	for _, m := range s.candidates() {
		s.push(m.to)
		if s.search() {
			return true
		}
		s.pop()
	}
	return false
}

// FindRoute returns a path that starts at vertex start and visits every vertex
// of g exactly once. ok is false if there is none. With threads <= 1 it runs
// entirely on the calling goroutine.
func FindRoute(g *Graph, start, threads int) (route []int, ok bool) {
	var stop atomic.Bool
	if threads <= 1 {
		s := newSearcher(g.Adj, []int{start}, &stop)
		if s.search() {
			return s.path, true
		}
		return nil, false
	}
	return findParallel(g.Adj, start, threads, &stop)
}

// split grows partial paths level by level until there are at least want of
// them. It returns early with a full route if it happens to reach one. No
// prefixes and no route means that no route exists.
func split(adj [][]int, start, want int, stop *atomic.Bool) (prefixes [][]int, route []int) {
	prefixes = [][]int{{start}}
	for len(prefixes) > 0 && len(prefixes) < want {
		var next [][]int
		for _, p := range prefixes {
			if len(p) == len(adj) {
				return nil, p
			}
			s := newSearcher(adj, p, stop)
			if !s.feasible() {
				continue
			}
			for _, m := range s.candidates() {
				next = append(next, append(slices.Clip(p), m.to))
			}
		}
		prefixes = next
	}
	return prefixes, nil
}

func findParallel(adj [][]int, start, threads int, stop *atomic.Bool) ([]int, bool) {
	prefixes, route := split(adj, start, threads*tasksPerThread, stop)
	if route != nil {
		return route, true
	}

	var (
		next  atomic.Int64
		found sync.Once
		wg    sync.WaitGroup
	)
	for range min(threads, len(prefixes)) {
		wg.Go(func() {
			for !stop.Load() {
				i := int(next.Add(1)) - 1
				if i >= len(prefixes) {
					return
				}
				s := newSearcher(adj, prefixes[i], stop)
				if s.search() {
					found.Do(func() {
						route = s.path
						stop.Store(true)
					})
				}
			}
		})
	}
	wg.Wait()
	return route, route != nil
}
