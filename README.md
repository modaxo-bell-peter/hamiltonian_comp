# hamiltonian_comp: Performance versus Clarity

**In short:** many years ago my colleagues and I wrote a Hamiltonian-path search in 13 programming
languages, to compare speed with the amount of code.  This month I asked Claude to solve the same
problem from scratch in each of those languages.  Claude's solutions ran between about 60 and
2,200 times faster than mine, on a larger problem (49 regions rather than 32), and cost about
30 cents in tokens per language.  They did it with a guided search, pruning and integer ids for
the states, none of which my benchmarked versions used, and those choices mattered more than the
language.

# Introduction

Many years ago, I helped to organise a development conference within our
company. Someone suggested we have some sort of programming competition.
Given that so much of what Modaxo does is around solving various versions of
the travelling salesman problem, I gave participants the opportunity
to implement a simplified
version of the travelling salesman problem: finding a
[Hamiltonian path](https://en.wikipedia.org/wiki/Hamiltonian_path). A Hamiltonian
path is a path in an undirected graph that visits all nodes exactly once.
For the programming competition, participants used Ruby, which was popular
at the time (particularly with me).

The challenge was to identify a Hamiltonian path that starts in Washington,
DC, and visits the 48 states of the contiguous United States.
The journey is only allowed to travel between neighbouring states.
To simplify things, I promoted WDC to a state, so the journey covers 49
regions. The Ruby version was too slow for
that, so the hand-written versions search only the 32 eastern states.

I used this as the starting point for an exploration of different programming
languages. I was interested in comparing expressiveness of language versus
execution speed.  This December 2026 I used my Christmas break to revisit
the original hand-crafted solutions and rerun the speed checks. But I also
used it as an opportunity to see how Claude would tackle the same problem,
this time with all 49 regions.

I start this essay with the results of my revisit. After that I explore
how Claude tackled it. I then muse over the strengths and weaknesses of
the Claude-based code versus my handcrafted code.

# The handcrafted solutions

## The original Ruby implementation

The original Ruby program does an exhaustive search with backtracking. It tries
every possible route until it finds one that visits all 32 eastern states exactly
once.

States are captured using Ruby's symbol type. The map is stored as a hashmap with
the index being the state and the value being an array of states that border the
indexed state. In my original implementation, this map was stored as a constant
in the source code.

The search uses two key structures, two arrays called @unvisited and @journey. The
algorithm recursively searches for a path. If it has reached a state, and the
@unvisited array is empty, it prints the results and returns true, returning all
the way up to the original invocation. If there are still states to visit but none of
the current state's neighbours is unvisited, it identifies the current
journey as a dead end, and returns false. Assuming some neighbours are
unvisited, it tries each of them recursively to find the path.

If a path exists, it will eventually find it. One interesting side observation was
that the Ruby code was so slow that it couldn't find a solution in a reasonable
time for all 49 regions, which is why it searches only the 32 eastern states.

## The other language implementations

After Ruby, my colleagues and I implemented various versions of the original algorithm:

- **Crystal**, given its similarity to Ruby, is almost identical.
- **Go and Dart** implement the same basic algorithm using equivalent language constructs
  to those used in Ruby.
- **Python, TypeScript, C#, Java and Rust** use a similar approach with the map being stored
  in a hashmap. However, rather than having an unvisited array, they simply scan
  the journey to establish whether a state has already been visited.
- **C++** takes a very different approach. The state of visits is stored as attributes
  on nodes in the map data structure directly. No arrays that need scanning.
- **Scala and Elixir** use a more functional approach, passing immutable data down each call.
  Elixir passes both a journey and an unvisited list. Scala keeps an immutable set of visited
  states and links nodes to each other directly.
- **Haskell** deletes the current state from the graph on each step. A neighbour lookup returns
  `Nothing` if it's already visited. Laziness gives the early exit, and the path comes out reversed.

No explicit attempt was made to make the algorithm multi-threaded. Some languages do inherently
include a degree of multi-threaded behaviour, for instance by having the garbage collector run in
its own thread.

# Results

This round of measurements was taken in December 2026 on a Dell XPS 13 (9350)
with an Intel Core Ultra 7 256V (8 cores) and 16 GB of memory, running
Ubuntu 26.04 LTS on mains power.  Only a terminal was running, apart from an
idle JetBrains Toolbox.  These are the versions used, with the date each was released:

| Language                  | Version | Released   |
|---------------------------|---------|------------|
| C++ (g++)                 | 15.2.0  | 2025-08-08 |
| C# (.NET)                 | 10.0.16 | 2026-12-08 |
| Crystal                   | 1.22.3  | 2026-11-13 |
| Dart                      | 3.14.5  | 2026-12-22 |
| Elixir                    | 1.20.5  | 2026-10-29 |
| Erlang/OTP (runs Elixir)  | 29.2.1  | 2026-12-21 |
| Go                        | 1.26.1  | 2026-03-06 |
| Haskell (GHC)             | 9.12.5  | 2026-12-08 |
| Java (OpenJDK)            | 26.0.2  | 2026-07-21 |
| Node.js (runs TypeScript) | 26.15.1 | 2026-12-17 |
| Python                    | 3.14.4  | 2026-04-07 |
| Ruby                      | 4.1.0   | 2026-12-25 |
| Rust                      | 1.101.0 | 2026-12-24 |
| Scala                     | 3.10.1  | 2026-11-11 |
| TypeScript (tsc)          | 7.1.2   | 2026-12-17 |

## The hand-written results

Measuring expressiveness is really difficult as it includes
personal preferences.  I therefore chose lines of code as a proxy. I accept this
is an indirect and somewhat flawed measure of that.

The figure is the number of lines of code counted by [tokei](https://github.com/XAMPPRocky/tokei)
(version 15.0), added up over the source files required to build and execute the
code.  Blank lines and comment lines are not counted; a line that holds both code and a
trailing comment is counted as code.  It is a count of lines of code, not of statements:
a line holding only a closing brace counts.  Build files such as `pom.xml` are not
counted, and the Elixir `.exc` file was counted as Elixir.  The hand-written versions were written
by different people, so the line counts reflect personal style as well as the language.

For most
languages the code was executed 5 times and the figure reported is the
mean.  For the programs that run a warm-up phase (Java, C#, Dart and Scala) the
search is repeated many times and the figure is the steady-state mean after
warm-up: for Java (Spring) and C# the mean of the last 5 of 30 runs; for pure Java
the program's own average of 10 runs after 30 warm-up runs; for Scala the mean of 5
runs after 30 warm-up runs; for Dart (run with `dart run`) the mean of the last
20 of 30 runs.  Ruby (run with `ruby --yjit`, which enables its JIT compiler) runs the search
20 times and the figure is the mean of all 20.  The first run in a process is usually a little
slower than the rest while the CPU speeds up.

And here are the results:

![Scatter Graph of language performance](./scatter_plot_comp.png)

The chart plots execution time (log scale) against lines of code as counted by
tokei, for the December 2026 run.  The same data as a table, fastest first:

| Language        | Speed (ms) | Lines of code | Notes on measurement approach |
|-----------------|-----------:|--------------:|:------|
| C++             |        2.5 |           217 |mean of three invocations of five runs each (individual runs ranged from 1.1 to 4.4 ms) |
| Dart            |        9.1 |           114 |       |
| C#              |       12.6 |           130 |       |
| Crystal         |       13.1 |           101 |       |
| Scala           |       13.4 |            90 |       |
| TypeScript      |       14.5 |           115 |Node 26.15.1; mean of nine invocations of five runs each.  Node 23.11.0 gave the same within noise |
| Java (pure)     |         28 |           123 |       |
| Rust            |       32.5 |           122 |       |
| Go              |       32.6 |           113 |       |
| Ruby (YJIT)     |       36.1 |            95 |run with `ruby --yjit`; mean of three invocations of 20 runs each |
| Elixir          |       37.8 |            96 |       |
| Haskell         |         38 |            96 |Haskell's `timeit` library reports CPU time in steps of 10 ms |
| Java (Spring)   |       43.2 |           125 |       |
| Python          |       74.9 |            84 |       |

What surprises me is that the difference in measured lines of code is not more
significant between Python, TypeScript, Ruby, Crystal, Elixir and Go.

Overall execution speed falls into four clusters:

- C++ way out ahead at around 2.5 ms
- A fast group between 9 and 15 ms: Dart, C#, Crystal, Scala and TypeScript
- A middle group between 28 and 43 ms: pure Java, Rust, Go, Ruby, Elixir, Haskell and Java (Spring)
- Python right at the back, at 75 ms

I was not surprised by the speeds of C++ or Python. It was what I was expecting. I was
surprised at the speeds of the fast group, particularly when compared to Rust and Go.

I investigated Rust and Go (the variants are in [`experiments/`](experiments/)). The search
makes 253,112 recursive calls, and nearly all the time goes on handling the state names as
strings: hashing them in Go, and hashing and scanning them in Rust. In scratch copies I replaced
the strings with integer ids and a flat array of booleans, keeping the same algorithm and the same
search order. Go dropped from about 32 ms to about 1 ms, and Rust from about 32 ms to about 1.5 ms,
level with or faster than my C++ (2.5 ms).  Dart, C# and TypeScript also use strings, so I don't
know why theirs cost less. I suspect their runtimes can compare strings by reference, but I
haven't tested that.

# Claude writing each version from scratch

## How I tasked Claude

The sessions used Claude Sonnet 5.6, each run headless from the command line with the same prompt
and no further help from me.  Each session was asked to write, in one specific language, its own
implementation of a search for a Hamiltonian path, although I did not mention the word Hamiltonian.
All implementations read the map from the same JSON file.

This is a different problem from the one measured above: the route must visit all 49 regions (the 48 states plus DC),
not just the 32 eastern ones.  I did not state whether the application should exploit multi-threading
but left that to Claude to decide.

Nearly every session reached the same approach without being told.  Ten of the thirteen (C++, Crystal, Dart, Go,
Haskell, Java, Python, Ruby, Scala and TypeScript) name Warnsdorff's rule in their code or comments.
This rule, which I was not aware of, says to always try next the neighbour with the fewest unvisited
neighbours. All thirteen mention dead-end or reachability checks.

All of them also turn the state codes into small integers and track the visited states in a bit mask
or a flat array.  Because the search is so well guided, twelve of the thirteen find a route in under a
millisecond. Python, at 1.23 ms, is the exception.

So Claude has done a much better job than I did.

## How do the different Claude implementations compare?

Here is the equivalent scatter plot for Claude's programs:

![Scatter plot of run time against lines of code for the Claude-written solutions](./scatter_plot_claude.png)

| Language   | Output tokens | Cost ($) | Claude's solution lines | Hand-written lines | Median (ms) |
|------------|--------------:|---------:|------------------------:|-------------------:|------------:|
| C++        |        18,525 |     0.37 |                     187 |                217 |       0.019 |
| C#         |        17,246 |     0.34 |                     200 |                130 |       0.075 |
| Crystal    |        14,596 |     0.38 |                     130 |                101 |       0.021 |
| Dart       |        16,355 |     0.32 |                     206 |                114 |       0.023 |
| Elixir     |        16,632 |     0.33 |                     174 |                 96 |       0.524 |
| Go         |        12,683 |     0.27 |                     204 |                113 |       0.015 |
| Haskell    |        17,301 |     0.36 |                     173 |                 96 |       0.226 |
| Java       |        19,027 |     0.35 |                     339 |                123 |       0.046 |
| Python     |        10,559 |     0.22 |                     173 |                 84 |       1.226 |
| Ruby       |        10,904 |     0.22 |                     131 |                 95 |       0.101 |
| Rust       |        16,492 |     0.33 |                     320 |                122 |       0.017 |
| Scala      |        15,251 |     0.30 |                     138 |                 90 |       0.080 |
| TypeScript |        13,696 |     0.27 |                     172 |                115 |       0.060 |

Explanation of the columns:
- **Output tokens** and **cost** are what the session generated and what it cost, taken from the transcript.  Cost includes
  reading the same context repeatedly, so the output tokens are the better measure of effort.  The thirteen sessions
  together produced 199,267 output tokens, cost $4.06 and took 24 minutes.
- **Claude's solution lines** are the lines of code (counted with tokei, as above) in the files that find the route and run the
  program.  They leave out the code that reads and validates the JSON, the tests and the build files.  **Hand-written lines** are
  the figures from the first results table (for Java, the pure Java version; Spring is 125).  They are not like for like: the hand-written
  versions solve the 32-state problem, with the map in the code, and have no file loading or tests (some take a start state on the
  command line), so Claude's versions do more work for their lines.
- **Median** is the median over three invocations of `./run.sh`, each of which reports its own median of 1000 runs of the
  route finder, on the same machine as above.  Ruby's `run.sh` runs `ruby --yjit`, as for the hand-written version.  The programs
  as committed time 10 runs, as the task asked, and print two decimals.  I raised that to 1000 runs and four decimals in
  scratch copies and changed nothing else, because ten runs include the JIT warm-up and two decimals are too coarse for times this
  small (Scala's median was 0.69 ms over 10 runs and 0.080 ms over 1000).  The raw figures are in
  [`results/timing_1000_runs.txt`](results/timing_1000_runs.txt).  Every route was checked
  independently against `states.json`: it starts at `wdc`, visits all 49 regions once, and uses only real borders.

Each language was generated once, so a different session might produce a different design and different costs.

The results are much more in line with what I would expect:
- The natively compiled languages (Go, Rust, C++, Crystal and Dart) are the fastest, all between
  0.015 and 0.023 ms. Worth saying that the differences between them are within the measurement
  tolerances (a single program's invocations varied by up to 50%).  Basically, they are all fast.
- VM/JIT languages form a second group at 0.05 to 0.10 ms (Java, TypeScript, C#, Scala and Ruby), although the
  spread is larger than for the first: Java's three invocations ranged from 0.026 to 0.056 ms.
  Ruby ran with its YJIT compiler switched on, as did my hand-written Ruby in the first table,
  so the two Ruby figures are comparable.
- Haskell, although natively compiled, is slower at 0.23 ms, and Elixir slower still at 0.52 ms (see below).
- Interpreted Python is the slowest, at 1.2 ms.
- Elixir was the only session to add concurrency unasked. By default it races as many search tasks as
  there are scheduler threads (8 here), each with a different seed, and takes the first answer.
  That may account for part of its 0.52 ms.

The three standout languages in terms of lines of code are Crystal, Ruby and Scala (130, 131 and 138 lines). Comparing the Ruby code to the Go
code, the Ruby code is if anything slightly more complex (it uses memoisation to avoid searching
the same path again). So the shorter code is a genuine advantage of the language.

In terms of token cost, Ruby and Python are the cheapest. Java is the most expensive, with C++ close behind.
Each language was run once, so differences of a couple of thousand tokens are noise; only Ruby and Python, at
about 10,500, clearly stand apart.

One session needed a rerun. Crystal's first attempt hit a missing system library on my machine (libpcre2-dev),
which caused a linker error and took several extra turns to diagnose, and used 19,591 output tokens. I installed
the library and ran Crystal again, and the Crystal figures here are from the second run: 14,596 tokens, and a
different, shorter solution. I did not rerun any other language.

## What of the elegance of the code

The chart shows the two line-count columns side by side.  The blue part of each bar is the hand-written solution, and the orange part is how much longer Claude's is (teal for C++, where Claude's is shorter).

![Bar chart of hand-written and Claude-written lines of code for each language](./loc_comparison.png)

C++ is the only language where Claude's solution is shorter than mine (187 lines against 217): my C++ stores
the visit state in the nodes themselves, which takes more code than the other versions.

Clearly, Claude's algorithms are more sophisticated so more lines of code is to be expected. That said,
when looking at the Ruby code, it reads almost like C code. If I had written the code, I would have
probably introduced a few extra classes to represent some of the concepts such as using an integer
to represent a set. I also spotted a few places where I believe a Ruby iterator could have been used
rather than a simple `while` loop.

# Conclusions

Claude did a better job than I did at constructing an algorithm. It used some concepts I was
not aware of. Claude's ability to come up with good implementations is not particularly
language dependent, although some languages are cheaper than others. If I was testing concepts
I would ask Claude to use Python. For production, I would choose the language that fits my
overall system architecture best.

