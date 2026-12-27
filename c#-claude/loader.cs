using System.Text.Json;

namespace Tour;

/// <summary>The data file is missing, unreadable or not a consistent map.</summary>
public sealed class MapException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>A validated map. Regions are numbered 0..Count-1 in file order.</summary>
public sealed class RegionMap
{
    private readonly Dictionary<string, int> _index;

    private RegionMap(string[] codes, int[][] neighbours)
    {
        Codes = codes;
        Neighbours = neighbours;
        _index = Enumerable.Range(0, codes.Length).ToDictionary(i => codes[i], StringComparer.Ordinal);
    }

    public IReadOnlyList<string> Codes { get; }

    /// <summary>Neighbours[i] lists the regions that share a border with region i.</summary>
    public int[][] Neighbours { get; }

    public int Count => Codes.Count;

    public int IndexOf(string code) =>
        _index.TryGetValue(code, out int i) ? i : throw new MapException($"unknown region '{code}'");

    /// <summary>The map containing only the given regions and the borders between them.</summary>
    public RegionMap Restrict(IEnumerable<string> codes)
    {
        int[] keep = codes.Select(IndexOf).Distinct().ToArray();
        var renumber = new int[Count];
        Array.Fill(renumber, -1);
        for (int i = 0; i < keep.Length; i++) renumber[keep[i]] = i;

        return new RegionMap(
            keep.Select(old => Codes[old]).ToArray(),
            keep.Select(old => Neighbours[old].Select(n => renumber[n]).Where(n => n >= 0).ToArray()).ToArray());
    }

    public static RegionMap Load(string path)
    {
        string json;
        try
        {
            json = File.ReadAllText(path);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException)
        {
            throw new MapException($"cannot read '{path}': {e.Message}", e);
        }
        return Parse(json);
    }

    public static RegionMap Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            return Build(document.RootElement);
        }
        catch (JsonException e)
        {
            throw new MapException($"invalid JSON: {e.Message}", e);
        }
    }

    private static RegionMap Build(JsonElement root)
    {
        var states = Property(root, "states", JsonValueKind.Object, "the top level");

        var codes = new List<string>();
        var borderCodes = new List<string[]>();
        var index = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (var region in states.EnumerateObject())
        {
            string code = region.Name;
            if (code.Length == 0) throw new MapException("a region has an empty code");
            if (!index.TryAdd(code, codes.Count)) throw new MapException($"region '{code}' appears twice");

            Property(region.Value, "name", JsonValueKind.String, $"region '{code}'");
            var borders = Property(region.Value, "borders", JsonValueKind.Array, $"region '{code}'");
            codes.Add(code);
            borderCodes.Add(borders.EnumerateArray().Select(b =>
                b.ValueKind == JsonValueKind.String
                    ? b.GetString()!
                    : throw new MapException($"region '{code}' has a border that is not a string")).ToArray());
        }

        var sets = new HashSet<int>[codes.Count];
        for (int i = 0; i < codes.Count; i++)
        {
            sets[i] = [];
            foreach (string other in borderCodes[i])
            {
                if (!index.TryGetValue(other, out int j))
                    throw new MapException($"region '{codes[i]}' borders unknown region '{other}'");
                if (i == j) throw new MapException($"region '{codes[i]}' borders itself");
                if (!sets[i].Add(j)) throw new MapException($"region '{codes[i]}' lists '{other}' twice");
            }
        }

        for (int i = 0; i < codes.Count; i++)
            foreach (int j in sets[i])
                if (!sets[j].Contains(i))
                    throw new MapException($"border '{codes[i]}' -> '{codes[j]}' is not mutual");

        return new RegionMap(codes.ToArray(), sets.Select(s => s.Order().ToArray()).ToArray());
    }

    private static JsonElement Property(JsonElement parent, string name, JsonValueKind kind, string where) =>
        parent.ValueKind == JsonValueKind.Object
        && parent.TryGetProperty(name, out var value)
        && value.ValueKind == kind
            ? value
            : throw new MapException($"{where} needs a '{name}' property of type {kind}");
}
