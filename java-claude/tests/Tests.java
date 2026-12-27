import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Random;

/** Self-contained tests; run with ./test.sh from any directory. */
public class Tests {

    private static int passed;
    private static int failed;
    private static Path root;
    private static Graph usa;

    interface Test {
        void run() throws Exception;
    }

    private static void test(String name, Test body) {
        try {
            body.run();
            passed++;
        } catch (Exception | AssertionError | StackOverflowError e) {
            failed++;
            System.out.println("FAIL " + name + ": " + e);
        }
    }

    private static void check(boolean condition, String message) {
        if (!condition) {
            throw new AssertionError(message);
        }
    }

    public static void main(String[] args) throws Exception {
        root = Path.of(args[0]);
        usa = Loader.load(root.resolve("states.json"));
        loaderTests();
        finderTests();
        cliTests();
        System.out.println(passed + " passed, " + failed + " failed");
        System.exit(failed == 0 ? 0 : 1);
    }

    private static void loaderTests() {
        test("loads the supplied map", () -> {
            check(usa.size() == 49, "expected 49 regions, got " + usa.size());
            check(usa.adj()[usa.indexOf("wdc")].length == 2, "wdc should have two borders");
        });
        test("parses escapes and ignores extra fields", () -> {
            Graph g = Loader.parse("{\"x\":[1,-2.5e3,true,false,null],\"states\":"
                    + "{\"\\u0061\":{\"name\":\"A \\\"q\\\"\",\"borders\":[]}}}");
            check(g.codes().equals(List.of("a")), "codes were " + g.codes());
        });
        String[][] invalid = {
            {"empty file", ""},
            {"truncated", "{\"states\":{"},
            {"trailing text", "{\"states\":{}} x"},
            {"bad number", "{\"states\":{},\"n\":01}"},
            {"trailing comma", "{\"states\":{},}"},
            {"deep nesting", "[".repeat(100_000)},
            {"not an object", "[]"},
            {"no states", "{}"},
            {"state not an object", "{\"states\":{\"a\":1}}"},
            {"no name", "{\"states\":{\"a\":{\"borders\":[]}}}"},
            {"no borders", "{\"states\":{\"a\":{\"name\":\"A\"}}}"},
            {"unknown border", map("a:zz")},
            {"border to itself", map("a:a")},
            {"border listed twice", map("a:b,b", "b:a")},
            {"one-way border", map("a:b", "b:")},
            {"duplicate state", map("a:", "a:")},
        };
        for (String[] c : invalid) {
            test("rejects " + c[0], () -> {
                try {
                    Loader.parse(c[1]);
                } catch (Loader.InvalidMapException expected) {
                    return;
                }
                throw new AssertionError("accepted");
            });
        }
        test("restrict keeps only borders between the chosen regions", () -> {
            Graph g = usa.restrict(List.of("va", "wdc", "md"));
            check(g.codes().equals(List.of("va", "wdc", "md")), "codes were " + g.codes());
            for (int[] neighbours : g.adj()) {
                check(neighbours.length == 2, "expected a triangle");
            }
        });
    }

    /** Builds a states document from entries such as "a:b,c". */
    private static String map(String... entries) {
        List<String> states = new ArrayList<>();
        for (String entry : entries) {
            String[] parts = entry.split(":", -1);
            String borders = parts[1].isEmpty() ? "" : "\"" + parts[1].replace(",", "\",\"") + "\"";
            states.add("\"" + parts[0] + "\":{\"name\":\"n\",\"borders\":[" + borders + "]}");
        }
        return "{\"states\":{" + String.join(",", states) + "}}";
    }

    private static void finderTests() {
        test("routes from wdc through every region", () -> {
            int[] path = Finder.find(usa, usa.indexOf("wdc"));
            check(path != null, "no route");
            checkRoute(usa, usa.indexOf("wdc"), path);
        });
        test("every start region is answered correctly and quickly", () -> {
            long before = System.nanoTime();
            for (int start = 0; start < usa.size(); start++) {
                int[] path = Finder.find(usa, start);
                if (path != null) {
                    checkRoute(usa, start, path);
                }
            }
            check(System.nanoTime() - before < 10_000_000_000L, "too slow");
            // Maine is a dead end, so starting beside it strands either Maine or the rest.
            check(Finder.find(usa, usa.indexOf("nh")) == null, "nh should have no route");
            check(Finder.find(usa, usa.indexOf("me")) != null, "me should have a route");
        });
        test("agrees with brute force on random graphs", () -> {
            Random random = new Random(42);
            for (int trial = 0; trial < 4000; trial++) {
                Graph g = randomGraph(random, 1 + random.nextInt(9), random.nextDouble());
                int start = random.nextInt(g.size());
                int[] path = Finder.find(g, start);
                boolean expected = bruteForce(g, start, new boolean[g.size()], g.size());
                check((path != null) == expected, "wrong answer on trial " + trial);
                if (path != null) {
                    checkRoute(g, start, path);
                }
            }
        });
        test("agrees with brute force on parts of the real map", () -> {
            Random random = new Random(7);
            for (int trial = 0; trial < 1000; trial++) {
                Graph g = connectedPart(random, 2 + random.nextInt(15));
                int start = random.nextInt(g.size());
                int[] path = Finder.find(g, start);
                boolean expected = bruteForce(g, start, new boolean[g.size()], g.size());
                check((path != null) == expected, "wrong answer on " + g.codes());
                if (path != null) {
                    checkRoute(g, start, path);
                }
            }
        });
        test("large parts of the real map finish quickly", () -> {
            Random random = new Random(3);
            long before = System.nanoTime();
            for (int trial = 0; trial < 500; trial++) {
                Graph g = connectedPart(random, 30 + random.nextInt(20));
                int[] path = Finder.find(g, 0);
                if (path != null) {
                    checkRoute(g, 0, path);
                }
            }
            check(System.nanoTime() - before < 20_000_000_000L, "too slow");
        });
        test("handles maps beyond 64 regions without stack overflow", () -> {
            int n = 3000;
            int[][] adj = new int[n][];
            List<String> codes = new ArrayList<>();
            for (int i = 0; i < n; i++) {
                codes.add("r" + i);
                adj[i] = i == 0 ? new int[] {1} : i == n - 1 ? new int[] {i - 1} : new int[] {i - 1, i + 1};
            }
            Graph chain = new Graph(codes, adj);
            checkRoute(chain, 0, Finder.find(chain, 0));
            check(Finder.find(chain, 1) == null, "middle of a chain has no route");
        });
    }

    private static Graph randomGraph(Random random, int n, double density) {
        List<List<Integer>> lists = new ArrayList<>();
        List<String> codes = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            lists.add(new ArrayList<>());
            codes.add("r" + i);
            for (int j = 0; j < i; j++) {
                if (random.nextDouble() < density) {
                    lists.get(i).add(j);
                    lists.get(j).add(i);
                }
            }
        }
        int[][] adj = lists.stream()
                .map(l -> l.stream().mapToInt(Integer::intValue).toArray())
                .toArray(int[][]::new);
        return new Graph(codes, adj);
    }

    private static Graph connectedPart(Random random, int size) {
        List<Integer> chosen = new ArrayList<>(List.of(random.nextInt(usa.size())));
        while (chosen.size() < size) {
            int from = chosen.get(random.nextInt(chosen.size()));
            int to = usa.adj()[from][random.nextInt(usa.adj()[from].length)];
            if (!chosen.contains(to)) {
                chosen.add(to);
            }
        }
        return usa.restrict(chosen.stream().map(usa.codes()::get).toList());
    }

    private static boolean bruteForce(Graph g, int v, boolean[] seen, int remaining) {
        if (remaining == 1) {
            return true;
        }
        seen[v] = true;
        boolean found = false;
        for (int w : g.adj()[v]) {
            if (!found && !seen[w]) {
                found = bruteForce(g, w, seen, remaining - 1);
            }
        }
        seen[v] = false;
        return found;
    }

    private static void checkRoute(Graph g, int start, int[] path) {
        check(path != null, "no route");
        check(path.length == g.size(), "route has " + path.length + " of " + g.size());
        check(path[0] == start, "wrong start");
        check(Arrays.stream(path).distinct().count() == g.size(), "region repeated");
        for (int i = 1; i < path.length; i++) {
            int to = path[i];
            check(Arrays.stream(g.adj()[path[i - 1]]).anyMatch(w -> w == to), "not a border at " + i);
        }
    }

    private record Result(int status, String out, String err) {
    }

    private static Result cli(String... args) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        ByteArrayOutputStream err = new ByteArrayOutputStream();
        List<String> all = new ArrayList<>(List.of("--file", root.resolve("states.json").toString()));
        if (Arrays.asList(args).contains("--file")) {
            all.clear();
        }
        all.addAll(List.of(args));
        int status = Main.run(all.toArray(String[]::new), new PrintStream(out), new PrintStream(err));
        return new Result(status, out.toString(), err.toString());
    }

    private static void checkAnswer(Result result, String route) {
        check(result.status() == 0, "status " + result.status() + " " + result.err());
        List<String> lines = result.out().lines().toList();
        check(lines.size() == 2, "output was " + result.out());
        check(lines.get(0).matches(route), "route was " + lines.get(0));
        check(lines.get(1).matches("Median time: \\d+\\.\\d\\d ms"), "last line " + lines.get(1));
    }

    private static void cliTests() {
        test("default start is wdc", () -> checkAnswer(cli(), "wdc(->[a-z]+){48}"));
        test("start can be chosen", () -> {
            checkAnswer(cli("me"), "me(->[a-z]+){48}");
            checkAnswer(cli("--start", "me"), "me(->[a-z]+){48}");
        });
        test("regions can be chosen", () ->
                checkAnswer(cli("--regions", "md, wdc,va"), "wdc->(md->va|va->md)"));
        test("start and regions together", () ->
                checkAnswer(cli("--start", "me", "--regions", "ma,nh,me"), "me->nh->ma"));
        test("reports when there is no route", () -> {
            checkAnswer(cli("nh"), "No route exists");
            checkAnswer(cli("--regions", "wdc,ca"), "No route exists");
        });
        test("reads a different map at run time", () -> {
            Path file = Files.createTempFile("map", ".json");
            try {
                Files.writeString(file, map("wdc:q", "q:wdc,z", "z:q"));
                checkAnswer(cli("--file", file.toString()), "wdc->q->z");
            } finally {
                Files.delete(file);
            }
        });
        String[][] badArguments = {
            {"zz"}, {"--start"}, {"--bogus"}, {"md", "va"},
            {"--regions", "md,va"}, {"--regions", "wdc,zz"}, {"--regions", "wdc,wdc"},
        };
        for (String[] args : badArguments) {
            test("rejects arguments " + Arrays.toString(args), () -> {
                Result result = cli(args);
                check(result.status() == 2 && result.out().isEmpty(), "status " + result.status());
                check(result.err().startsWith("error: "), "stderr " + result.err());
            });
        }
        test("reports a missing file", () -> {
            Result result = cli("--file", "/no/such/file");
            check(result.status() == 1 && result.err().contains("no such file"), result.err());
        });
        test("median of an even count", () ->
                check(Main.median(new long[] {4, 1, 3, 2}) == 2.5, "wrong median"));
        test("run.sh works from another directory", () -> runScript());
    }

    private static void runScript() throws IOException, InterruptedException {
        Process process = new ProcessBuilder(root.resolve("run.sh").toString(), "me")
                .directory(new File("/"))
                .redirectError(ProcessBuilder.Redirect.INHERIT)
                .start();
        String out = new String(process.getInputStream().readAllBytes());
        checkAnswer(new Result(process.waitFor(), out, ""), "me(->[a-z]+){48}");
    }
}
