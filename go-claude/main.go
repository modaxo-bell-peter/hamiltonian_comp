// Command tour finds a route that visits every region of a map exactly once.
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
)

const timedRuns = 10

func main() {
	defaultMap := "states.json"
	if exe, err := os.Executable(); err == nil {
		defaultMap = filepath.Join(filepath.Dir(exe), defaultMap)
	}
	if err := run(os.Args[1:], defaultMap, os.Stdout, os.Stderr); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return
		}
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
}

func run(args []string, defaultMap string, stdout, stderr io.Writer) error {
	flags := flag.NewFlagSet("tour", flag.ContinueOnError)
	flags.SetOutput(stderr)
	file := flags.String("map", defaultMap, "map file to read")
	start := flags.String("start", "wdc", "code of the region to start from")
	regions := flags.String("regions", "", "comma-separated codes to visit (default: all)")
	if err := flags.Parse(args); err != nil {
		return err
	}
	if flags.NArg() > 0 {
		return fmt.Errorf("unexpected argument %q", flags.Arg(0))
	}

	m, err := Load(*file)
	if err != nil {
		return err
	}
	// An explicitly empty list is a mistake, not a request for every region.
	flags.Visit(func(f *flag.Flag) {
		if f.Name == "regions" {
			m, err = restrict(m, strings.Split(*regions, ","))
		}
	})
	if err != nil {
		return err
	}
	from, ok := m.Index(*start)
	if !ok {
		return fmt.Errorf("start region %q is not among the regions to visit", *start)
	}

	var route []int
	var found bool
	times := make([]time.Duration, timedRuns)
	for i := range times {
		began := time.Now()
		route, found = FindRoute(m.Adj, from)
		times[i] = time.Since(began)
	}

	if found {
		codes := make([]string, len(route))
		for i, v := range route {
			codes[i] = m.Codes[v]
		}
		fmt.Fprintln(stdout, strings.Join(codes, "->"))
	} else {
		fmt.Fprintln(stdout, "No route exists")
	}
	fmt.Fprintf(stdout, "Median time: %.2f ms\n", float64(median(times))/float64(time.Millisecond))
	return nil
}

// restrict returns the part of m made of the given regions and the borders
// between them.
func restrict(m *Map, codes []string) (*Map, error) {
	keep := make([]int, 0, len(codes))
	for _, code := range codes {
		code = strings.TrimSpace(code)
		i, ok := m.Index(code)
		if !ok {
			return nil, fmt.Errorf("unknown region %q", code)
		}
		keep = append(keep, i)
	}
	slices.Sort(keep)
	keep = slices.Compact(keep)

	sub := &Map{Codes: make([]string, len(keep)), Adj: make([][]int, len(keep))}
	for i, old := range keep {
		sub.Codes[i] = m.Codes[old]
		for _, n := range m.Adj[old] {
			if j, ok := slices.BinarySearch(keep, n); ok {
				sub.Adj[i] = append(sub.Adj[i], j)
			}
		}
	}
	return sub, nil
}

func median(d []time.Duration) time.Duration {
	s := slices.Sorted(slices.Values(d))
	return (s[(len(s)-1)/2] + s[len(s)/2]) / 2
}
