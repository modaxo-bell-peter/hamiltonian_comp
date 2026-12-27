package main

import (
	"path/filepath"
	"slices"
	"testing"
)

func TestLoadSuppliedData(t *testing.T) {
	m, err := Load("states.json")
	if err != nil {
		t.Fatal(err)
	}
	if len(m.Codes) != 49 {
		t.Fatalf("got %d regions, want 49", len(m.Codes))
	}
	wdc, _ := m.Index("wdc")
	var got []string
	for _, j := range m.Adj[wdc] {
		got = append(got, m.Codes[j])
	}
	if !slices.Equal(got, []string{"md", "va"}) {
		t.Errorf("wdc borders %v", got)
	}
}

func TestParseRejectsBadData(t *testing.T) {
	cases := map[string]string{
		"not JSON":       `{`,
		"wrong type":     `{"states":[]}`,
		"no states":      `{}`,
		"empty states":   `{"states":{}}`,
		"empty code":     `{"states":{"":{"name":"A","borders":[]}}}`,
		"no name":        `{"states":{"a":{"borders":[]}}}`,
		"no borders":     `{"states":{"a":{"name":"A"}}}`,
		"unknown border": `{"states":{"a":{"name":"A","borders":["z"]}}}`,
		"self border":    `{"states":{"a":{"name":"A","borders":["a"]}}}`,
		"one-way":        `{"states":{"a":{"name":"A","borders":["b"]},"b":{"name":"B","borders":[]}}}`,
		"duplicate":      `{"states":{"a":{"name":"A","borders":["b","b"]},"b":{"name":"B","borders":["a"]}}}`,
	}
	for name, text := range cases {
		if _, err := Parse([]byte(text)); err == nil {
			t.Errorf("%s: accepted %s", name, text)
		}
	}
}

func TestLoadMissingFile(t *testing.T) {
	if _, err := Load(filepath.Join(t.TempDir(), "none.json")); err == nil {
		t.Error("no error for missing file")
	}
}
