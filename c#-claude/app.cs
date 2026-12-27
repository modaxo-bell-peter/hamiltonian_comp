using System.Diagnostics;
using System.Globalization;

namespace Tour;

public sealed record Options(int Threads, string Start, string[]? Regions, string? File)
{
    public const string Usage =
        "usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]";

    public static Options Parse(IReadOnlyList<string> args)
    {
        var options = new Options(1, "wdc", null, null);
        for (int i = 0; i < args.Count; i += 2)
        {
            string name = args[i];
            if (name is not ("--threads" or "--start" or "--regions" or "--file"))
                throw new ArgumentException($"unknown argument '{name}'");
            if (i + 1 == args.Count) throw new ArgumentException($"{name} needs a value");
            string value = args[i + 1];
            options = name switch
            {
                "--threads" => options with
                {
                    Threads = int.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture, out int n) && n >= 1
                        ? n
                        : throw new ArgumentException($"--threads needs a positive whole number, not '{value}'"),
                },
                "--start" => options with { Start = value },
                "--regions" => options with
                {
                    Regions = value.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries),
                },
                _ => options with { File = value },
            };
        }
        return options;
    }
}

public static class App
{
    private const int Runs = 10;

    public static int Run(IReadOnlyList<string> args, TextWriter output, TextWriter error)
    {
        try
        {
            Options options = Options.Parse(args);
            RegionMap map = Loader.Load(options.File ?? DefaultFile());
            if (options.Regions is not null) map = map.Restrict(options.Regions);
            int start = map.IndexOf(options.Start);
            // More threads than cores would only get in each other's way.
            int threads = Math.Min(options.Threads, Environment.ProcessorCount);

            var times = new double[Runs];
            int[]? route = null;
            for (int run = 0; run < Runs; run++)
            {
                long before = Stopwatch.GetTimestamp();
                route = Solver.FindRoute(map, start, threads);
                times[run] = Stopwatch.GetElapsedTime(before).TotalMilliseconds;
            }

            output.WriteLine(route is null ? "No route exists" : string.Join("->", route.Select(i => map.Codes[i])));
            output.WriteLine(string.Create(CultureInfo.InvariantCulture, $"Median time: {Median(times):F2} ms"));
            return 0;
        }
        catch (ArgumentException e)
        {
            error.WriteLine($"error: {e.Message}\n{Options.Usage}");
            return 2;
        }
        catch (MapException e)
        {
            error.WriteLine($"error: {e.Message}");
            return 1;
        }
    }

    public static double Median(IEnumerable<double> values)
    {
        double[] sorted = values.Order().ToArray();
        return (sorted[(sorted.Length - 1) / 2] + sorted[sorted.Length / 2]) / 2;
    }

    /// <summary>states.json beside the project, found by walking up from the build output.</summary>
    private static string DefaultFile()
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            string path = Path.Combine(dir.FullName, "states.json");
            if (System.IO.File.Exists(path)) return path;
        }
        return "states.json";
    }
}
