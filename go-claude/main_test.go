package main

import (
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

var timeLine = regexp.MustCompile(`^Median time: \d+\.\d\d ms$`)

// runTour returns the first line of output, after checking the output's shape.
func runTour(t *testing.T, args ...string) string {
	t.Helper()
	var out strings.Builder
	if err := run(args, "states.json", &out, io.Discard); err != nil {
		t.Fatal(err)
	}
	lines := strings.Split(strings.TrimSuffix(out.String(), "\n"), "\n")
	if len(lines) != 2 || !timeLine.MatchString(lines[1]) {
		t.Fatalf("unexpected output:\n%s", out.String())
	}
	return lines[0]
}

func TestDefaultRun(t *testing.T) {
	codes := strings.Split(runTour(t), "->")
	if len(codes) != 49 || codes[0] != "wdc" {
		t.Errorf("route %v", codes)
	}
}

func TestOptions(t *testing.T) {
	cases := []struct {
		args []string
		want string
	}{
		{[]string{"-regions", "wdc,md,de"}, "wdc->md->de"},
		{[]string{"-regions", "de, md,wdc,md", "-start", "de"}, "de->md->wdc"},
		{[]string{"-regions", "me", "-start", "me"}, "me"},
		{[]string{"-regions", "wdc,me"}, "No route exists"},
		{[]string{"-start", "nh"}, "No route exists"},
	}
	for _, c := range cases {
		if got := runTour(t, c.args...); got != c.want {
			t.Errorf("%q: got %q, want %q", c.args, got, c.want)
		}
	}
}

// The borders must come from the file, not from the program.
func TestOtherMap(t *testing.T) {
	path := filepath.Join(t.TempDir(), "map.json")
	text := `{"states":{
		"x":{"name":"X","borders":["y"]},
		"y":{"name":"Y","borders":["x","z"]},
		"z":{"name":"Z","borders":["y"]}}}`
	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatal(err)
	}
	if got := runTour(t, "-map", path, "-start", "z"); got != "z->y->x" {
		t.Errorf("got %q", got)
	}
}

func TestBadArguments(t *testing.T) {
	for _, args := range [][]string{
		{"-start", "zz"},
		{"-regions", "md,va"}, // default start not included
		{"-regions", "wdc,zz"},
		{"-regions", ""},
		{"-map", "missing.json"},
		{"-nonsense"},
		{"stray"},
	} {
		if err := run(args, "states.json", io.Discard, io.Discard); err == nil {
			t.Errorf("%q: no error", args)
		}
	}
}

func TestMedian(t *testing.T) {
	if got := median([]time.Duration{9, 1, 5, 3}); got != 4 {
		t.Errorf("got %d, want 4", got)
	}
}

// run.sh must work from a clean checkout and from any directory.
func TestRunScript(t *testing.T) {
	if testing.Short() {
		t.Skip("builds the program")
	}
	script, err := filepath.Abs("run.sh")
	if err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(script, "-start", "me")
	cmd.Dir = t.TempDir()
	out, err := cmd.CombinedOutput()
	if err != nil || !strings.HasPrefix(string(out), "me->nh->") {
		t.Fatalf("%v:\n%s", err, out)
	}
}
