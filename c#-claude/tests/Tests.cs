using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;
using Tour;

// A small test runner: the .NET SDK does not ship with a test framework.

string root = AppContext.BaseDirectory;
while (!File.Exists(Path.Combine(root, "run.sh")))
    root = Path.GetDirectoryName(Path.TrimEndingDirectorySeparator(root)) ?? throw new Exception("run.sh not found");
string statesFile = Path.Combine(root, "states.json");
RegionMap usa = Loader.Load(statesFile);
int failed = 0, passed = 0;

void Test(string name, Action body)
{
    try { body(); passed++; }
    catch (Exception e) { failed++; Console.WriteLine($"FAIL {name}: {e.Message}"); }
}

void Check(bool condition, string what = "check failed")
{
    if (!condition) throw new Exception(what);
}

void CheckRoute(RegionMap map, int start, int[]? route)
{
    Check(route is not null, $"no route from {map.Codes[start]}");
    Check(route![0] == start, "wrong start");
    Check(route.Length == map.Count && route.Distinct().Count() == map.Count, "not every region exactly once");
    for (int i = 1; i < route.Length; i++)
        Check(map.Borders[route[i - 1]].Contains(route[i]), $"{map.Codes[route[i - 1]]} and {map.Codes[route[i]]} do not border");
}

// An independent, pruning-free search to compare against on small maps.
bool BruteForce(RegionMap map, int at, HashSet<int> seen) =>
    seen.Count == map.Count ||
    map.Borders[at].Any(n =>
    {
        if (!seen.Add(n)) return false;
        bool found = BruteForce(map, n, seen);
        seen.Remove(n);
        return found;
    });

RegionMap FromEdges(int count, IEnumerable<(int A, int B)> edges)
{
    var borders = Enumerable.Range(0, count).Select(_ => new HashSet<int>()).ToArray();
    foreach (var (a, b) in edges)
    {
        borders[a].Add(b);
        borders[b].Add(a);
    }
    return new RegionMap(Enumerable.Range(0, count).Select(i => $"r{i}").ToArray(), borders.Select(s => s.ToArray()).ToArray());
}

RegionMap Grid(int width, int height) => FromEdges(width * height,
    from y in Enumerable.Range(0, height)
    from x in Enumerable.Range(0, width)
    from step in new[] { (X: 1, Y: 0), (X: 0, Y: 1) }
    where x + step.X < width && y + step.Y < height
    select (y * width + x, (y + step.Y) * width + x + step.X));

(int Code, string Out, string Err) RunApp(params string[] arguments)
{
    var output = new StringWriter();
    var error = new StringWriter();
    int code = App.Run(arguments, output, error);
    return (code, output.ToString(), error.ToString());
}

int[] threadCounts = [1, 2, 8];

Test("the data loads", () =>
{
    Check(usa.Count == 49, $"{usa.Count} regions");
    using var json = JsonDocument.Parse(File.ReadAllText(statesFile));
    foreach (JsonProperty state in json.RootElement.GetProperty("states").EnumerateObject())
        Check(usa.Borders[usa.IndexOf(state.Name)].Select(n => usa.Codes[n])
            .SequenceEqual(state.Value.GetProperty("borders").EnumerateArray().Select(b => b.GetString()!)));
});

foreach (var (name, json) in new[]
{
    ("not JSON", "{"),
    ("no states", "{}"),
    ("not an object", "[]"),
    ("no name", """{"states":{"a":{"borders":[]}}}"""),
    ("no borders", """{"states":{"a":{"name":"A"}}}"""),
    ("border not a string", """{"states":{"a":{"name":"A","borders":[1]}}}"""),
    ("unknown border", """{"states":{"a":{"name":"A","borders":["b"]}}}"""),
    ("self border", """{"states":{"a":{"name":"A","borders":["a"]}}}"""),
    ("one-way border", """{"states":{"a":{"name":"A","borders":["b"]},"b":{"name":"B","borders":[]}}}"""),
    ("duplicate region", """{"states":{"a":{"name":"A","borders":[]},"a":{"name":"A","borders":[]}}}"""),
    ("duplicate border", """{"states":{"a":{"name":"A","borders":["b","b"]},"b":{"name":"B","borders":["a"]}}}"""),
})
    Test($"rejects {name}", () =>
    {
        try { Loader.Parse(json); }
        catch (MapException) { return; }
        throw new Exception("accepted");
    });

foreach (int threads in threadCounts)
{
    Test($"route from wdc, {threads} threads", () =>
    {
        int start = usa.IndexOf("wdc");
        CheckRoute(usa, start, Solver.FindRoute(usa, start, threads));
    });

    // Maine has a single border and New Hampshire is its only way in.
    Test($"every start region, {threads} threads", () =>
    {
        string[] impossible = ["ct", "ga", "ma", "nh", "ny", "ri", "vt"];
        var clock = Stopwatch.StartNew();
        for (int start = 0; start < usa.Count; start++)
        {
            int[]? route = Solver.FindRoute(usa, start, threads);
            if (impossible.Contains(usa.Codes[start])) Check(route is null, $"route from {usa.Codes[start]}");
            else CheckRoute(usa, start, route);
        }
        Check(clock.Elapsed < TimeSpan.FromSeconds(10), "too slow");
    });

    Test($"agrees with brute force on random maps, {threads} threads", () =>
    {
        var random = new Random(1);
        for (int trial = 0; trial < 1500; trial++)
        {
            int count = random.Next(1, 10);
            double density = random.NextDouble();
            RegionMap map = FromEdges(count,
                from a in Enumerable.Range(0, count)
                from b in Enumerable.Range(0, a)
                where random.NextDouble() < density
                select (a, b));
            int start = random.Next(count);
            int[]? route = Solver.FindRoute(map, start, threads);
            Check((route is not null) == BruteForce(map, start, [start]), $"trial {trial}");
            if (route is not null) CheckRoute(map, start, route);
        }
    });

    // Either side of the 64 and 128 region limits of the fixed-width bit masks.
    Test($"large maps, {threads} threads", () =>
    {
        foreach (int length in new[] { 64, 65, 128, 129, 300 })
        {
            RegionMap line = FromEdges(length, Enumerable.Range(1, length - 1).Select(i => (i - 1, i)));
            CheckRoute(line, 0, Solver.FindRoute(line, 0, threads));
            Check(Solver.FindRoute(line, 1, threads) is null);
        }
        foreach (RegionMap grid in new[] { Grid(10, 10), Grid(15, 15) })
            CheckRoute(grid, 0, Solver.FindRoute(grid, 0, threads));
    });

    // An odd grid entered on the minority colour: the whole tree has to be searched.
    Test($"exhaustive search finds nothing, {threads} threads", () =>
        Check(Solver.FindRoute(Grid(5, 5), 1, threads) is null));
}

Test("one thread stays off the thread pool", () =>
{
    Thread.Sleep(200);
    long before = ThreadPool.CompletedWorkItemCount;
    Solver.FindRoute(Grid(5, 5), 1, 1);
    Thread.Sleep(200);
    Check(ThreadPool.CompletedWorkItemCount == before);
});

Test("a different list of regions", () =>
{
    RegionMap newEngland = usa.Restrict(["me", "nh", "vt", "ma", "ri", "ct"]);
    Check(newEngland.Count == 6);
    int start = newEngland.IndexOf("me");
    CheckRoute(newEngland, start, Solver.FindRoute(newEngland, start));
    RegionMap apart = usa.Restrict(["wdc", "me"]);
    Check(Solver.FindRoute(apart, 0) is null);
    Check(Solver.FindRoute(usa.Restrict(["wdc"]), 0)!.SequenceEqual([0]));
});

Test("output format", () =>
{
    var (code, output, _) = RunApp("--file", statesFile, "--threads", "4");
    Check(code == 0);
    Check(Regex.IsMatch(output, @"^wdc(->[a-z]{2,3}){48}\nMedian time: \d+\.\d\d ms\n$"), output);
});

Test("start and regions options", () =>
{
    var (code, output, _) = RunApp("--start", "me", "--regions", "me,nh,vt");
    Check(code == 0 && output.StartsWith("me->nh->vt\n"), output);
});

Test("no route message", () =>
{
    var (code, output, _) = RunApp("--start", "ny");
    Check(code == 0 && output.StartsWith("No route exists\nMedian time: "), output);
});

Test("bad input is reported", () =>
{
    foreach (string[] arguments in new string[][]
    {
        ["--threads", "0"], ["--threads", "x"], ["--threads"], ["--bogus", "1"],
        ["--start", "zz"], ["--regions", "me,nh"], ["--regions", "wdc,zz"], ["--file", "missing.json"],
    })
    {
        var (code, output, error) = RunApp(arguments);
        Check(code != 0 && output == "" && error.StartsWith("error: "), string.Join(' ', arguments));
    }
});

Test("median", () =>
{
    Check(App.Median([3, 1, 2]) == 2);
    Check(App.Median([4, 1, 3, 2]) == 2.5);
});

Test("run.sh", () =>
{
    var info = new ProcessStartInfo(Path.Combine(root, "run.sh"), ["--threads", "2"]) { RedirectStandardOutput = true };
    using var process = Process.Start(info)!;
    string output = process.StandardOutput.ReadToEnd();
    process.WaitForExit();
    Check(process.ExitCode == 0 && output.StartsWith("wdc->") && output.TrimEnd().Split('\n')[^1].StartsWith("Median time: "), output);
});

Console.WriteLine($"{passed} passed, {failed} failed");
return failed == 0 ? 0 : 1;
