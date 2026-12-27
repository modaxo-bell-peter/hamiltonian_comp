package main

// FindRoute returns a Hamiltonian path that begins at start, as vertex indices,
// and reports whether one exists. adj must describe an undirected simple graph
// and start must be one of its vertices.
//
// The search is an exhaustive depth-first backtracking, so a false result is a
// proof that there is no route.
func FindRoute(adj [][]int, start int) ([]int, bool) {
	n := len(adj)
	s := &search{
		adj:     adj,
		visited: make([]bool, n),
		path:    make([]int, 0, n),
		disc:    make([]int, n),
		low:     make([]int, n),
	}
	if !s.extend(start) {
		return nil, false
	}
	return s.path, true
}

type search struct {
	adj     [][]int
	visited []bool // vertices on path
	path    []int

	// Scratch space for feasible.
	disc, low           []int
	clock, leaves, seps int
}

// extend appends v to the path and tries to complete it.
func (s *search) extend(v int) bool {
	s.path = append(s.path, v)
	s.visited[v] = true
	if len(s.path) == len(s.adj) {
		return true
	}
	if s.feasible(v) {
		for _, next := range s.candidates(v) {
			if s.extend(next) {
				return true
			}
		}
	}
	s.path = s.path[:len(s.path)-1]
	s.visited[v] = false
	return false
}

// candidates lists the unvisited neighbours of v, most constrained first
// (Warnsdorff's rule).
func (s *search) candidates(v int) []int {
	var next, free []int
	for _, u := range s.adj[v] {
		if s.visited[u] {
			continue
		}
		d := 0
		for _, w := range s.adj[u] {
			if !s.visited[w] {
				d++
			}
		}
		i := len(next)
		next, free = append(next, u), append(free, d)
		for ; i > 0 && free[i-1] > d; i-- {
			next[i], free[i] = next[i-1], free[i-1]
			next[i-1], free[i-1] = u, d
		}
	}
	return next
}

// feasible applies a necessary condition for the path, now ending at v, to be
// completable. Take the graph made of v and all unvisited vertices. A path
// from v can only cover it if it is connected and its biconnected blocks form a
// single chain with v at one end: once a path leaves a block through a cut
// vertex it can never return. This covers isolated regions, two dead ends, and
// much larger traps.
func (s *search) feasible(v int) bool {
	clear(s.disc)
	s.clock, s.leaves, s.seps = 0, 0, 0

	s.clock++
	s.disc[v], s.low[v] = s.clock, s.clock
	children := 0
	for _, u := range s.adj[v] {
		if s.visited[u] || s.disc[u] != 0 {
			continue
		}
		if children++; children > 1 {
			return false // v separates the remainder into two parts
		}
		s.visit(u, v)
	}
	// The root edge closes the block containing v. It counts as a leaf only if
	// there are no other blocks.
	if s.seps == 0 {
		s.leaves++
	}
	reached := s.clock == len(s.adj)-len(s.path)+1
	return reached && s.leaves == 1
}

// visit is Tarjan's articulation point search. It counts in seps the blocks
// found below the root's, and in leaves those with no further block beneath.
func (s *search) visit(u, parent int) {
	s.clock++
	s.disc[u], s.low[u] = s.clock, s.clock
	for _, w := range s.adj[u] {
		if w == parent || (s.visited[w] && w != s.path[len(s.path)-1]) {
			continue
		}
		if s.disc[w] != 0 {
			s.low[u] = min(s.low[u], s.disc[w])
			continue
		}
		before := s.seps
		s.visit(w, u)
		s.low[u] = min(s.low[u], s.low[w])
		if s.low[w] >= s.disc[u] { // u cuts off the block entered through w
			if s.seps == before {
				s.leaves++
			}
			s.seps++
		}
	}
}
