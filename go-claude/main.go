// Command hamiltonian finds a route that visits every region of a map exactly
// once, moving only between regions that share a border.
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"time"
)

const timedRuns = 10

func main() {
	err := run(os.Args[1:], os.Stdout, os.Stderr)
	if err != nil && !errors.Is(err, flag.ErrHelp) {
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
}

// defaultData is the states.json next to the program, so that it can be run
// from any directory.
func defaultData() string {
	exe, err := os.Executable()
	if err == nil {
		path := filepath.Join(filepath.Dir(exe), "states.json")
		if _, err := os.Stat(path); err == nil {
			return path
		}
	}
	return "states.json"
}

func run(args []string, stdout, stderr io.Writer) error {
	flags := flag.NewFlagSet("hamiltonian", flag.ContinueOnError)
	flags.SetOutput(stderr)
	threads := flags.Int("threads", 1, "maximum number of cores to use")
	start := flags.String("start", "wdc", "region code to start from")
	regions := flags.String("regions", "", "comma-separated region codes to visit (default all)")
	data := flags.String("data", defaultData(), "map file")
	if err := flags.Parse(args); err != nil {
		return err
	}
	if flags.NArg() > 0 {
		return fmt.Errorf("unexpected argument %q", flags.Arg(0))
	}
	if *threads < 1 {
		return errors.New("--threads must be at least 1")
	}

	g, err := LoadFile(*data)
	if err != nil {
		return err
	}
	if *regions != "" {
		codes := strings.Split(*regions, ",")
		for i := range codes {
			codes[i] = strings.TrimSpace(codes[i])
		}
		if g, err = g.Subset(codes); err != nil {
			return err
		}
	}
	from, ok := g.Index(*start)
	if !ok {
		return fmt.Errorf("start region %q is not among the regions to visit", *start)
	}

	workers := min(*threads, runtime.NumCPU())
	defer runtime.GOMAXPROCS(runtime.GOMAXPROCS(workers))

	var route []int
	var found bool
	times := make([]time.Duration, timedRuns)
	for i := range times {
		begin := time.Now()
		route, found = FindRoute(g, from, workers)
		times[i] = time.Since(begin)
	}

	if found {
		codes := make([]string, len(route))
		for i, v := range route {
			codes[i] = g.Codes[v]
		}
		fmt.Fprintln(stdout, strings.Join(codes, "->"))
	} else {
		fmt.Fprintln(stdout, "No route exists")
	}
	fmt.Fprintf(stdout, "Median time: %.2f ms\n", median(times).Seconds()*1000)
	return nil
}

func median(times []time.Duration) time.Duration {
	sorted := slices.Sorted(slices.Values(times))
	n := len(sorted)
	return (sorted[(n-1)/2] + sorted[n/2]) / 2
}
