package main

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
)

// Map is a validated set of regions and their borders.
type Map struct {
	Codes []string // sorted region codes
	Adj   [][]int  // Adj[i] lists the indices bordering Codes[i], ascending
}

// Index returns the position of code in Codes.
func (m *Map) Index(code string) (int, bool) {
	return slices.BinarySearch(m.Codes, code)
}

// Load reads and validates a map file.
func Load(path string) (*Map, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	m, err := Parse(data)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return m, nil
}

// Parse validates the JSON text of a map.
func Parse(data []byte) (*Map, error) {
	var file struct {
		States map[string]struct {
			Name    string   `json:"name"`
			Borders []string `json:"borders"`
		} `json:"states"`
	}
	if err := json.Unmarshal(data, &file); err != nil {
		return nil, fmt.Errorf("invalid JSON: %w", err)
	}
	if len(file.States) == 0 {
		return nil, fmt.Errorf(`no regions under "states"`)
	}

	m := &Map{Codes: make([]string, 0, len(file.States))}
	for code := range file.States {
		if code == "" {
			return nil, fmt.Errorf("empty region code")
		}
		m.Codes = append(m.Codes, code)
	}
	slices.Sort(m.Codes)

	m.Adj = make([][]int, len(m.Codes))
	for i, code := range m.Codes {
		state := file.States[code]
		if state.Name == "" {
			return nil, fmt.Errorf("region %q has no name", code)
		}
		if state.Borders == nil {
			return nil, fmt.Errorf("region %q has no borders list", code)
		}
		for _, other := range state.Borders {
			j, ok := m.Index(other)
			switch {
			case !ok:
				return nil, fmt.Errorf("region %q borders unknown region %q", code, other)
			case i == j:
				return nil, fmt.Errorf("region %q borders itself", code)
			case slices.Contains(m.Adj[i], j):
				return nil, fmt.Errorf("region %q lists %q twice", code, other)
			case !slices.Contains(file.States[other].Borders, code):
				return nil, fmt.Errorf("border %q-%q is not mutual", code, other)
			}
			m.Adj[i] = append(m.Adj[i], j)
		}
		slices.Sort(m.Adj[i])
	}
	return m, nil
}
