using System.Diagnostics;
using System.Globalization;

namespace Tour;

public static class Cli
{
    private const int Runs = 10;

    private const string Usage = """
        Usage: run.sh [--start CODE] [--regions CODE,CODE,...] [--file PATH]
          --start    region the route begins in (default: wdc)
          --regions  visit only these regions (default: every region in the file)
          --file     map to read (default: states.json beside the program)
        """;

    /// <returns>0 on success (including "No route exists"), 1 for bad data, 2 for bad arguments.</returns>
    public static int Run(string[] args, TextWriter output, TextWriter error)
    {
        var options = new Dictionary<string, string>();
        for (int i = 0; i < args.Length; i += 2)
        {
            if (args[i] is "--help" or "-h")
            {
                output.WriteLine(Usage);
                return 0;
            }
            if (args[i] is not ("--start" or "--regions" or "--file")
                || i + 1 == args.Length
                || !options.TryAdd(args[i], args[i + 1]))
            {
                error.WriteLine(Usage);
                return 2;
            }
        }

        try
        {
            var map = RegionMap.Load(options.GetValueOrDefault("--file") ?? DefaultFile());
            if (options.TryGetValue("--regions", out string? list))
                map = map.Restrict(list.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries));
            int start = map.IndexOf(options.GetValueOrDefault("--start", "wdc"));

            var (route, median) = Measure(map.Neighbours, start);
            output.WriteLine(route is null ? "No route exists" : string.Join("->", route.Select(i => map.Codes[i])));
            output.WriteLine(string.Create(CultureInfo.InvariantCulture, $"Median time: {median:F2} ms"));
            return 0;
        }
        catch (MapException e)
        {
            error.WriteLine($"error: {e.Message}");
            return 1;
        }
    }

    private static (int[]? Route, double Median) Measure(int[][] neighbours, int start)
    {
        int[]? route = null;
        var times = new double[Runs];
        for (int run = 0; run < Runs; run++)
        {
            long began = Stopwatch.GetTimestamp();
            route = RouteFinder.Find(neighbours, start);
            times[run] = Stopwatch.GetElapsedTime(began).TotalMilliseconds;
        }
        Array.Sort(times);
        return (route, (times[(Runs - 1) / 2] + times[Runs / 2]) / 2);
    }

    // The build output lives below the project directory, so search upwards for the data.
    private static string DefaultFile()
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            string path = Path.Combine(dir.FullName, "states.json");
            if (File.Exists(path)) return path;
        }
        return "states.json";
    }
}
