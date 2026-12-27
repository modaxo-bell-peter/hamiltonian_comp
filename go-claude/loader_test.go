package main

import (
	"slices"
	"strings"
	"testing"
)

func TestLoadRealData(t *testing.T) {
	g := realMap(t)
	if len(g.Codes) != 49 {
		t.Fatalf("got %d regions, want 49", len(g.Codes))
	}
	dc, ok := g.Index("wdc")
	if !ok {
		t.Fatal("wdc missing")
	}
	var got []string
	for _, v := range g.Adj[dc] {
		got = append(got, g.Codes[v])
	}
	if want := []string{"md", "va"}; !slices.Equal(got, want) {
		t.Errorf("wdc borders %v, want %v", got, want)
	}
}

func TestLoadRejectsBadInput(t *testing.T) {
	cases := map[string]struct{ json, want string }{
		"not JSON":       {`nonsense`, "invalid JSON"},
		"trailing data":  {`{"states":{"a":{"name":"A","borders":[]}}} x`, "unexpected data"},
		"wrong type":     {`{"states":{"a":{"name":"A","borders":"b"}}}`, "invalid JSON"},
		"no states":      {`{}`, "no states"},
		"empty code":     {`{"states":{"":{"name":"A","borders":[]}}}`, "empty region code"},
		"no name":        {`{"states":{"a":{"borders":[]}}}`, "no name"},
		"unknown border": {`{"states":{"a":{"name":"A","borders":["z"]}}}`, "unknown region"},
		"self border":    {`{"states":{"a":{"name":"A","borders":["a"]}}}`, "borders itself"},
		"duplicate":      {`{"states":{"a":{"name":"A","borders":["b","b"]},"b":{"name":"B","borders":["a"]}}}`, "twice"},
		"one way":        {`{"states":{"a":{"name":"A","borders":["b"]},"b":{"name":"B","borders":[]}}}`, "not mutual"},
	}
	for name, c := range cases {
		t.Run(name, func(t *testing.T) {
			_, err := Load(strings.NewReader(c.json))
			if err == nil || !strings.Contains(err.Error(), c.want) {
				t.Errorf("error %v, want one containing %q", err, c.want)
			}
		})
	}
}

func TestSubset(t *testing.T) {
	g := realMap(t)
	sub, err := g.Subset([]string{"wdc", "va", "md", "me"})
	if err != nil {
		t.Fatal(err)
	}
	edges := 0
	for _, adj := range sub.Adj {
		edges += len(adj)
	}
	if len(sub.Codes) != 4 || edges != 6 { // the triangle wdc-va-md, plus me alone
		t.Errorf("got %d regions and %d half-edges", len(sub.Codes), edges)
	}
	for _, bad := range [][]string{{"wdc", "zz"}, {"wdc", "wdc"}} {
		if _, err := g.Subset(bad); err == nil {
			t.Errorf("Subset(%v) succeeded", bad)
		}
	}
}
