# Touring the eastern United States, in Java

Needs a JDK (17 or later). No other dependencies.

    ./run.sh                                  # from wdc, through every region
    ./run.sh me                               # a different start (or --start me)
    ./run.sh --start me --regions me,nh,ma    # only these regions
    ./run.sh --file other.json                # a different map
    ./test.sh                                 # tests

- `Loader.java` reads and validates the map. The JDK has no JSON library, so it
  has its own small parser.
- `Graph.java` holds the map as `int` adjacency arrays.
- `Finder.java` is a depth-first search with Warnsdorff ordering, pruning on
  biconnected components and a memo of failed states.
- `Main.java` handles the arguments, timing and output.

The reported time is the median of 10 searches in one JVM, without a separate
warm-up, so it includes some JIT compilation.
