import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.stream.Collectors;

/** Command line entry point. */
final class Main {

    private static final int RUNS = 10;
    private static final String DEFAULT_START = "wdc";
    private static final String USAGE = """
            usage: run.sh [START] [--start CODE] [--regions CODE,CODE,...] [--file PATH]
              START, --start  region to start from (default: wdc)
              --regions       visit only these regions (default: every region in the file)
              --file          map to read (default: states.json beside run.sh)""";

    public static void main(String[] args) {
        System.exit(run(args, System.out, System.err));
    }

    /** Returns the exit status: 0 for an answer, 1 for a bad map, 2 for bad arguments. */
    static int run(String[] args, PrintStream out, PrintStream err) {
        String start = null;
        String regions = null;
        String file = System.getProperty("states.default", "states.json");
        for (int i = 0; i < args.length; i++) {
            String arg = args[i];
            if (arg.equals("--help") || arg.equals("-h")) {
                out.println(USAGE);
                return 0;
            }
            boolean takesValue = arg.equals("--start") || arg.equals("--regions") || arg.equals("--file");
            if (takesValue && i + 1 == args.length) {
                return usageError(err, arg + " needs a value");
            }
            if (arg.equals("--regions")) {
                regions = args[++i];
            } else if (arg.equals("--file")) {
                file = args[++i];
            } else if (arg.equals("--start") || !arg.startsWith("-")) {
                if (start != null) {
                    return usageError(err, "more than one start region given");
                }
                start = takesValue ? args[++i] : arg;
            } else {
                return usageError(err, "unknown option: " + arg);
            }
        }
        if (start == null) {
            start = DEFAULT_START;
        }

        Graph graph;
        try {
            graph = Loader.load(Path.of(file));
        } catch (NoSuchFileException e) {
            err.println("error: no such file: " + file);
            return 1;
        } catch (IOException | Loader.InvalidMapException e) {
            err.println("error: cannot load " + file + ": " + e.getMessage());
            return 1;
        }

        if (regions != null) {
            List<String> wanted = Arrays.stream(regions.split(",")).map(String::strip)
                    .filter(code -> !code.isEmpty()).toList();
            try {
                graph = graph.restrict(wanted);
            } catch (IllegalArgumentException e) {
                return usageError(err, e.getMessage());
            }
        }
        int from = graph.indexOf(start);
        if (from < 0) {
            return usageError(err, "start region is not among the regions to visit: " + start);
        }

        int[] path = null;
        long[] nanos = new long[RUNS];
        for (int i = 0; i < RUNS; i++) {
            long before = System.nanoTime();
            path = Finder.find(graph, from);
            nanos[i] = System.nanoTime() - before;
        }

        out.println(format(graph, path));
        out.printf(Locale.ROOT, "Median time: %.2f ms%n", median(nanos) / 1e6);
        return 0;
    }

    static String format(Graph graph, int[] path) {
        if (path == null) {
            return "No route exists";
        }
        return Arrays.stream(path).mapToObj(graph.codes()::get).collect(Collectors.joining("->"));
    }

    static double median(long[] values) {
        long[] sorted = values.clone();
        Arrays.sort(sorted);
        int mid = sorted.length / 2;
        return sorted.length % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0;
    }

    private static int usageError(PrintStream err, String message) {
        err.println("error: " + message);
        err.println(USAGE);
        return 2;
    }
}
