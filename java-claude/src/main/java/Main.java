import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.Optional;

/** Command line entry point. */
public final class Main {
    private static final int RUNS = 10;
    private static final String USAGE =
            "usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]";

    private Main() {}

    public static void main(String[] args) {
        System.exit(run(args, System.out, System.err));
    }

    /** Returns the process exit status. */
    static int run(String[] args, PrintStream out, PrintStream err) {
        int threads = 1;
        String start = "wdc";
        List<String> regions = null;
        Path file = Path.of(System.getProperty("tour.map", "states.json"));
        try {
            for (int i = 0; i < args.length; i += 2) {
                if (i + 1 == args.length) {
                    throw new IllegalArgumentException("missing value for " + args[i] + "\n" + USAGE);
                }
                String value = args[i + 1];
                switch (args[i]) {
                    case "--threads" -> threads = Integer.parseInt(value);
                    case "--start" -> start = value;
                    case "--regions" -> regions = Arrays.stream(value.split(","))
                            .map(String::strip).toList();
                    case "--file" -> file = Path.of(value);
                    default -> throw new IllegalArgumentException(
                            "unknown option " + args[i] + "\n" + USAGE);
                }
            }

            var borders = Loader.load(file);
            var wanted = regions == null ? borders.keySet() : regions;
            try (var finder = new RouteFinder(threads)) {
                Optional<List<String>> route = Optional.empty();
                long[] nanos = new long[RUNS];
                for (int i = 0; i < RUNS; i++) {
                    long before = System.nanoTime();
                    route = finder.find(borders, start, wanted);
                    nanos[i] = System.nanoTime() - before;
                }
                out.println(route.map(r -> String.join("->", r)).orElse("No route exists"));
                out.printf(Locale.ROOT, "Median time: %.2f ms%n", median(nanos) / 1e6);
            }
            return 0;
        } catch (IOException | IllegalArgumentException e) {
            err.println("error: " + e.getMessage());
            return 1;
        }
    }

    static double median(long[] values) {
        long[] sorted = values.clone();
        Arrays.sort(sorted);
        int middle = sorted.length / 2;
        return sorted.length % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0;
    }
}
