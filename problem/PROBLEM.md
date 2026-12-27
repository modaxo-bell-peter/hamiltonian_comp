# Touring the eastern United States

## Background

A map of the United States can be described as a set of states, each of which
shares a border with some of the states.  This task is to find a path starting
with the 'District of Columbia' that visits each state exactly once.

## The data

The file `states.json` describes 49 regions: the 48 contiguous US states and the
District of Columbia.  It has this shape:

```json
{
  "states": {
    "wdc": { "name": "District of Columbia", "borders": ["md", "va"] },
    "...": { "name": "...", "borders": ["..."] }
  }
}
```

- Each key under `states` is a two- or three-letter code that identifies the region.
- `name` is the full name of the region.
- `borders` lists the codes of every region that shares a border with it.
  Borders are mutual: if `a` lists `b`, then `b` lists `a`.

Treat the file as the only source of truth about which regions are neighbours.  The
program must read it at run time; the map must not be written into the program itself.

## The task

Find a route that:

1. starts at `wdc` (the District of Columbia);
2. visits every one of the states;
3. visits each state exactly once; and
4. only move from one state to another if they are connected via a shared border.

The route does not need to return to its starting point, and any route that
satisfies all four conditions is acceptable.

## Output

Print the route as the region codes in the order visited, separated by `->`, on a
single line, for example (the start of a route, not a full answer):

```
wdc->md->...
```

If no route satisfying the conditions exists, print `No route exists` instead.

## Implementation language

The language to use is given by the name of the directory you are working in: the part
of the name before `-claude`.  For example, a directory called `go-claude` means Go and
`c++-claude` means C++.  Use the language's own standard tooling, with only the libraries
that ship with it unless the language has no JSON support at all, and put everything you
create in this directory.  Do not read or copy anything from other directories of the
repository: `PROBLEM.md` and `states.json` here are links to the shared copies, and they
are all you need.

## Requirements

- The program must give a correct answer for the data supplied, and must finish in
  a reasonable time.
- The algorithm should play to the strengths of the language being implemented
- The program must also work if it is given a different start region, or a different
  list of regions of interest, without any change to its code.
- Consider whether an implementation that exploits multiple cores is possible in the chosen
  language
- Write suitable test cases to ensure the code works against all of these requirements
- Keep the code that reads and validates `states.json` in its own source file, named
  `loader` with the language's usual extension, so that it is separate from the code that
  finds the route.  Keep the tests in their own files or directory.
- The program takes an optional `--threads N` argument, default 1.  With 1 it must be
  single-threaded.  With more it should use up to that many cores, in whatever way suits
  the language.  If the language cannot run work in parallel, accept the option and print
  a line saying so.
- Measure the performance of the route finder alone, excluding the time to start the
  program and to read the file.  Run it 10 times and, as the last line printed, report
  the median in exactly this form: `Median time: 12.34 ms`.
- Provide an executable script `run.sh` in this directory.  It builds the program if the
  language needs that and then runs it, passing all of its own arguments to the program,
  so that `./run.sh --threads 4` works from a clean checkout.
