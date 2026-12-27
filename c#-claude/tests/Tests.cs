// A small self-contained test runner: the SDK ships without a test framework.
using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;
using Tour;

string root = args[0];
string dataFile = Path.Combine(root, "states.json");
var usa = RegionMap.Load(dataFile);
int failures = 0, total = 0;

void Test(string name, Action body)
{
    total++;
    try { body(); }
    catch (Exception e)
    {
        failures++;
        Console.WriteLine($"FAIL {name}: {e.Message}");
    }
}

static void Check(bool condition, string message)
{
    if (!condition) throw new Exception(message);
}

static void CheckRoute(int[][] graph, int start, int[]? route)
{
    Check(route is not null, "no route found");
    Check(route!.Length == graph.Length, "wrong number of regions");
    Check(route[0] == start, "wrong start");
    Check(route.Distinct().Count() == route.Length, "region repeated");
    for (int i = 1; i < route.Length; i++)
        Check(graph[route[i - 1]].Contains(route[i]), $"no border between steps {i - 1} and {i}");
}

static int[][] Graph(int count, IEnumerable<(int A, int B)> edges)
{
    var lists = Enumerable.Range(0, count).Select(_ => new List<int>()).ToArray();
    foreach (var (a, b) in edges)
    {
        lists[a].Add(b);
        lists[b].Add(a);
    }
    return lists.Select(l => l.ToArray()).ToArray();
}

// Exhaustive search with no pruning, as an independent reference.
static bool BruteForce(int[][] graph, int at, bool[] seen, int left)
{
    if (left == 0) return true;
    foreach (int next in graph[at])
    {
        if (seen[next]) continue;
        seen[next] = true;
        bool found = BruteForce(graph, next, seen, left - 1);
        seen[next] = false;
        if (found) return true;
    }
    return false;
}

(int Code, string Out, string Err) RunCli(params string[] arguments)
{
    var output = new StringWriter();
    var error = new StringWriter();
    int code = Cli.Run(arguments, output, error);
    return (code, output.ToString(), error.ToString());
}

// ---- The supplied data ----

Test("data: 49 regions", () => Check(usa.Count == 49, $"got {usa.Count}"));

Test("data: route from wdc is valid and ends in Maine", () =>
{
    int start = usa.IndexOf("wdc");
    var route = RouteFinder.Find(usa.Neighbours, start);
    CheckRoute(usa.Neighbours, start, route);
    Check(usa.Codes[route![^1]] == "me", "Maine has one neighbour, so it must be last");
});

Test("data: every start region gives a valid answer quickly", () =>
{
    var clock = Stopwatch.StartNew();
    int solved = 0;
    for (int start = 0; start < usa.Count; start++)
    {
        var route = RouteFinder.Find(usa.Neighbours, start);
        if (route is null) continue;
        CheckRoute(usa.Neighbours, start, route);
        solved++;
    }
    Check(solved > 0, "nothing solved");
    Check(clock.Elapsed < TimeSpan.FromSeconds(30), $"took {clock.Elapsed}");
    Console.WriteLine($"  {solved} of {usa.Count} start regions have a route ({clock.ElapsedMilliseconds} ms for all)");
});

// ---- Lists of regions ----

Test("subset: borders to excluded regions are ignored", () =>
{
    var map = usa.Restrict(["wdc", "md", "va"]);
    Check(map.Count == 3, "wrong size");
    CheckRoute(map.Neighbours, map.IndexOf("wdc"), RouteFinder.Find(map.Neighbours, map.IndexOf("wdc")));
});

Test("subset: New England from each of its regions", () =>
{
    var map = usa.Restrict(["me", "nh", "vt", "ma", "ct", "ri"]);
    CheckRoute(map.Neighbours, map.IndexOf("me"), RouteFinder.Find(map.Neighbours, map.IndexOf("me")));
    for (int s = 0; s < map.Count; s++)
    {
        var seen = new bool[map.Count];
        seen[s] = true;
        var route = RouteFinder.Find(map.Neighbours, s);
        Check((route is not null) == BruteForce(map.Neighbours, s, seen, map.Count - 1), $"wrong for {map.Codes[s]}");
        if (route is not null) CheckRoute(map.Neighbours, s, route);
    }
});

Test("subset: disconnected regions have no route", () =>
{
    var map = usa.Restrict(["wdc", "md", "ca"]);
    Check(RouteFinder.Find(map.Neighbours, 0) is null, "found an impossible route");
});

Test("subset: a single region", () =>
    Check(RouteFinder.Find(usa.Restrict(["wdc"]).Neighbours, 0) is [0], "expected just the start"));

Test("subset: random region lists finish quickly from every start", () =>
{
    var random = new Random(2024);
    double slowest = 0;
    for (int trial = 0; trial < 300; trial++)
    {
        var codes = usa.Codes.ToArray();
        random.Shuffle(codes);
        // Mostly large lists, where a search that prunes badly would take longest.
        var map = usa.Restrict(codes.Take(random.Next(30, usa.Count + 1)));
        for (int s = 0; s < map.Count; s++)
        {
            var clock = Stopwatch.StartNew();
            var route = RouteFinder.Find(map.Neighbours, s);
            slowest = Math.Max(slowest, clock.Elapsed.TotalMilliseconds);
            if (route is not null) CheckRoute(map.Neighbours, s, route);
        }
    }
    // Random removals often disconnect the map, so also drop only a few regions at a time.
    for (int trial = 0; trial < 300; trial++)
    {
        var codes = usa.Codes.ToArray();
        random.Shuffle(codes);
        var map = usa.Restrict(codes.Skip(random.Next(1, 5)));
        for (int s = 0; s < map.Count; s++)
        {
            var clock = Stopwatch.StartNew();
            var route = RouteFinder.Find(map.Neighbours, s);
            slowest = Math.Max(slowest, clock.Elapsed.TotalMilliseconds);
            if (route is not null) CheckRoute(map.Neighbours, s, route);
        }
    }
    Console.WriteLine($"  slowest search over random region lists: {slowest:F1} ms");
    Check(slowest < 5000, $"slowest search took {slowest} ms");
});

// ---- The search itself ----

Test("search: agrees with brute force on random graphs", () =>
{
    var random = new Random(12345);
    for (int trial = 0; trial < 4000; trial++)
    {
        int n = random.Next(1, 11);
        double density = random.NextDouble();
        var edges = from a in Enumerable.Range(0, n)
                    from b in Enumerable.Range(a + 1, n - a - 1)
                    where random.NextDouble() < density
                    select (a, b);
        var graph = Graph(n, edges.ToList());
        int start = random.Next(n);
        var seen = new bool[n];
        seen[start] = true;
        bool expected = BruteForce(graph, start, seen, n - 1);
        var route = RouteFinder.Find(graph, start);
        Check((route is not null) == expected, $"trial {trial}: expected {expected}");
        if (route is not null) CheckRoute(graph, start, route);
    }
});

// Sizes either side of each bit-mask width.
foreach (int n in new[] { 63, 64, 65, 127, 128, 129, 300 })
{
    Test($"search: chain of {n} regions", () =>
    {
        var graph = Graph(n, Enumerable.Range(0, n - 1).Select(i => (i, i + 1)));
        CheckRoute(graph, 0, RouteFinder.Find(graph, 0));
        Check(RouteFinder.Find(graph, n / 2) is null, "a route from the middle is impossible");
    });
}

// ---- Loading and validation ----

static string Json(string states) => "{\"states\":{" + states + "}}";
static string Region(string code, string borders) => $$"""
    "{{code}}":{"name":"{{code}}","borders":[{{borders}}]}
    """;

foreach (var (name, json) in new (string, string)[]
{
    ("not JSON", "{"),
    ("no states", "{}"),
    ("top level is an array", "[]"),
    ("states is an array", """{"states":[]}"""),
    ("region is not an object", Json("\"a\":1")),
    ("missing name", Json("""  "a":{"borders":[]}  """)),
    ("missing borders", Json("""  "a":{"name":"A"}  """)),
    ("border is not a string", Json(Region("a", "1"))),
    ("unknown neighbour", Json(Region("a", "\"zz\""))),
    ("borders itself", Json(Region("a", "\"a\""))),
    ("repeated border", Json(Region("a", "\"b\",\"b\"") + "," + Region("b", "\"a\""))),
    ("one-way border", Json(Region("a", "\"b\"") + "," + Region("b", ""))),
    ("repeated region", Json(Region("a", "") + "," + Region("a", ""))),
})
{
    Test($"loader: rejects {name}", () =>
    {
        try { RegionMap.Parse(json); }
        catch (MapException) { return; }
        throw new Exception("accepted");
    });
}

// ---- Command line ----

Test("cli: default output", () =>
{
    var (code, output, _) = RunCli("--file", dataFile);
    string[] lines = output.TrimEnd().Split('\n');
    Check(code == 0 && lines.Length == 2, output);
    var route = lines[0].Trim().Split("->").Select(usa.IndexOf).ToArray();
    CheckRoute(usa.Neighbours, usa.IndexOf("wdc"), route);
    Check(Regex.IsMatch(lines[1].Trim(), @"^Median time: \d+\.\d\d ms$"), lines[1]);
});

Test("cli: finds states.json by itself", () => Check(RunCli().Code == 0, "failed"));

Test("cli: start and region list", () =>
{
    var (code, output, _) = RunCli("--file", dataFile, "--regions", "me,nh,vt", "--start", "me");
    Check(code == 0 && output.StartsWith("me->nh->vt"), output);
});

Test("cli: no route", () =>
{
    var (code, output, _) = RunCli("--file", dataFile, "--regions", "wdc,ca");
    Check(code == 0 && output.StartsWith("No route exists"), output);
    Check(output.TrimEnd().Split('\n')[^1].StartsWith("Median time: "), "median must be last");
});

Test("cli: errors", () =>
{
    Check(RunCli("--start", "zz").Code == 1, "unknown start");
    Check(RunCli("--regions", "md,va").Code == 1, "default start not in list");
    Check(RunCli("--file", "/nonexistent").Code == 1, "missing file");
    Check(RunCli("--start").Code == 2, "missing value");
    Check(RunCli("--bogus", "x").Code == 2, "unknown option");
});

Test("cli: the map is read at run time", () =>
{
    string path = Path.GetTempFileName();
    try
    {
        File.WriteAllText(path, JsonSerializer.Serialize(new
        {
            states = new Dictionary<string, object>
            {
                ["x"] = new { name = "X", borders = new[] { "y" } },
                ["y"] = new { name = "Y", borders = new[] { "x" } },
            },
        }));
        var (code, output, error) = RunCli("--file", path, "--start", "y");
        Check(code == 0 && output.StartsWith("y->x"), output + error);
    }
    finally { File.Delete(path); }
});

Test("run.sh: builds, passes arguments, works from another directory", () =>
{
    var info = new ProcessStartInfo(Path.Combine(root, "run.sh"), ["--start", "me", "--regions", "me,nh"])
    {
        WorkingDirectory = Path.GetTempPath(),
        RedirectStandardOutput = true,
    };
    using var process = Process.Start(info)!;
    string output = process.StandardOutput.ReadToEnd();
    process.WaitForExit();
    Check(process.ExitCode == 0 && output.StartsWith("me->nh\n"), output);
});

Console.WriteLine($"{total - failures}/{total} tests passed");
return failures == 0 ? 0 : 1;
