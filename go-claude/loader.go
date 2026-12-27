package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"maps"
	"os"
	"slices"
)

// Graph is an undirected map of regions. Vertex i has code Codes[i] and
// neighbours Adj[i].
type Graph struct {
	Codes []string
	Adj   [][]int
	index map[string]int
}

// Index returns the vertex number of a region code.
func (g *Graph) Index(code string) (int, bool) {
	i, ok := g.index[code]
	return i, ok
}

type fileData struct {
	States map[string]struct {
		Name    string   `json:"name"`
		Borders []string `json:"borders"`
	} `json:"states"`
}

// LoadFile reads and validates the map stored in the named file.
func LoadFile(path string) (*Graph, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	g, err := Load(f)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return g, nil
}

// Load reads and validates a map. Vertices are numbered in code order, so the
// result does not depend on the order of the file.
func Load(r io.Reader) (*Graph, error) {
	dec := json.NewDecoder(r)
	var data fileData
	if err := dec.Decode(&data); err != nil {
		return nil, fmt.Errorf("invalid JSON: %w", err)
	}
	if _, err := dec.Token(); err != io.EOF {
		return nil, errors.New("invalid JSON: unexpected data after the top-level object")
	}
	if len(data.States) == 0 {
		return nil, errors.New("no states defined")
	}

	g := &Graph{Codes: slices.Sorted(maps.Keys(data.States)), index: map[string]int{}}
	for i, code := range g.Codes {
		if code == "" {
			return nil, errors.New("empty region code")
		}
		g.index[code] = i
	}
	g.Adj = make([][]int, len(g.Codes))
	for i, code := range g.Codes {
		state := data.States[code]
		if state.Name == "" {
			return nil, fmt.Errorf("region %q has no name", code)
		}
		for _, other := range state.Borders {
			j, ok := g.index[other]
			switch {
			case !ok:
				return nil, fmt.Errorf("region %q borders unknown region %q", code, other)
			case i == j:
				return nil, fmt.Errorf("region %q borders itself", code)
			case slices.Contains(g.Adj[i], j):
				return nil, fmt.Errorf("region %q lists border %q twice", code, other)
			case !slices.Contains(data.States[other].Borders, code):
				return nil, fmt.Errorf("border %q-%q is not mutual", code, other)
			}
			g.Adj[i] = append(g.Adj[i], j)
		}
		slices.Sort(g.Adj[i])
	}
	return g, nil
}

// Subset returns the map restricted to the given regions and the borders
// between them.
func (g *Graph) Subset(codes []string) (*Graph, error) {
	sub := &Graph{Codes: slices.Clone(codes), index: map[string]int{}}
	slices.Sort(sub.Codes)
	for i, code := range sub.Codes {
		if _, ok := g.index[code]; !ok {
			return nil, fmt.Errorf("unknown region %q", code)
		}
		if _, dup := sub.index[code]; dup {
			return nil, fmt.Errorf("region %q listed twice", code)
		}
		sub.index[code] = i
	}
	sub.Adj = make([][]int, len(sub.Codes))
	for i, code := range sub.Codes {
		for _, n := range g.Adj[g.index[code]] {
			if j, ok := sub.index[g.Codes[n]]; ok {
				sub.Adj[i] = append(sub.Adj[i], j)
			}
		}
	}
	return sub, nil
}
