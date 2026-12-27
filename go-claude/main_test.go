package main

import (
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

func output(t *testing.T, args ...string) []string {
	t.Helper()
	var out strings.Builder
	if err := run(append([]string{"--data", "states.json"}, args...), &out, io.Discard); err != nil {
		t.Fatal(err)
	}
	return strings.Split(strings.TrimSuffix(out.String(), "\n"), "\n")
}

var medianLine = regexp.MustCompile(`^Median time: \d+\.\d\d ms$`)

func TestOutput(t *testing.T) {
	cases := []struct {
		name  string
		args  []string
		route *regexp.Regexp
	}{
		{"default", nil, regexp.MustCompile(`^wdc(->[a-z]+){48}$`)},
		{"threads", []string{"--threads", "4"}, regexp.MustCompile(`^wdc(->[a-z]+){48}$`)},
		{"other start", []string{"--start", "me"}, regexp.MustCompile(`^me->nh(->[a-z]+){47}$`)},
		{"regions", []string{"--regions", "wdc, md,de"}, regexp.MustCompile(`^wdc->md->de$`)},
		{"no route", []string{"--regions", "wdc,me"}, regexp.MustCompile(`^No route exists$`)},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			lines := output(t, c.args...)
			if len(lines) != 2 || !c.route.MatchString(lines[0]) || !medianLine.MatchString(lines[1]) {
				t.Errorf("unexpected output %q", lines)
			}
		})
	}
}

// A different data file needs no change to the code.
func TestOtherData(t *testing.T) {
	path := filepath.Join(t.TempDir(), "map.json")
	data := `{"states":{"x":{"name":"X","borders":["y"]},"y":{"name":"Y","borders":["x"]}}}`
	if err := os.WriteFile(path, []byte(data), 0o600); err != nil {
		t.Fatal(err)
	}
	var out strings.Builder
	if err := run([]string{"--data", path, "--start", "y"}, &out, io.Discard); err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(out.String(), "y->x\n") {
		t.Errorf("unexpected output %q", out.String())
	}
}

func TestBadArguments(t *testing.T) {
	for _, args := range [][]string{
		{"--threads", "0"},
		{"--threads", "two"},
		{"--start", "zz"},
		{"--regions", "md,va"}, // leaves out the default start
		{"--regions", "wdc,zz"},
		{"--data", "missing.json"},
		{"stray"},
	} {
		if err := run(args, io.Discard, io.Discard); err == nil {
			t.Errorf("run(%q) succeeded", args)
		}
	}
}

func TestMedian(t *testing.T) {
	if got := median([]time.Duration{4, 100, 2, 6}); got != 5 {
		t.Errorf("median = %d, want 5", got)
	}
}
