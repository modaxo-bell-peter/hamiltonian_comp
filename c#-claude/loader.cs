using System.Text.Json;

namespace Tour;

/// <summary>The map file, or a request made of it, is not usable.</summary>
public sealed class MapException(string message) : Exception(message);

/// <summary>
/// A validated map. Regions are numbered 0..Count-1; borders are mutual and never
/// refer to the region itself.
/// </summary>
public sealed record RegionMap(IReadOnlyList<string> Codes, IReadOnlyList<int[]> Borders)
{
    public int Count => Codes.Count;

    public int IndexOf(string code)
    {
        for (int i = 0; i < Codes.Count; i++)
            if (Codes[i] == code) return i;
        throw new MapException($"unknown region '{code}'");
    }

    /// <summary>The map made of only the given regions and the borders between them.</summary>
    public RegionMap Restrict(IEnumerable<string> codes)
    {
        int[] kept = codes.Select(IndexOf).Distinct().ToArray();
        var renumber = new Dictionary<int, int>();
        foreach (int old in kept) renumber.Add(old, renumber.Count);

        return new RegionMap(
            kept.Select(old => Codes[old]).ToArray(),
            kept.Select(old => Borders[old].Where(renumber.ContainsKey).Select(n => renumber[n]).ToArray())
                .ToArray());
    }
}

public static class Loader
{
    public static RegionMap Load(string path)
    {
        string text;
        try
        {
            text = File.ReadAllText(path);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            throw new MapException($"cannot read '{path}': {e.Message}");
        }
        return Parse(text);
    }

    public static RegionMap Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            return Read(document.RootElement);
        }
        catch (JsonException e)
        {
            throw new MapException($"invalid JSON: {e.Message}");
        }
    }

    private static RegionMap Read(JsonElement root)
    {
        JsonElement states = Member(root, "states", JsonValueKind.Object, "the document");

        var codes = new List<string>();
        var index = new Dictionary<string, int>();
        var listed = new List<List<string>>();
        foreach (JsonProperty state in states.EnumerateObject())
        {
            string code = state.Name;
            if (code.Length == 0) throw new MapException("empty region code");
            if (!index.TryAdd(code, codes.Count)) throw new MapException($"region '{code}' appears twice");
            codes.Add(code);

            Member(state.Value, "name", JsonValueKind.String, $"region '{code}'");
            var borders = new List<string>();
            foreach (JsonElement border in Member(state.Value, "borders", JsonValueKind.Array, $"region '{code}'").EnumerateArray())
            {
                if (border.ValueKind != JsonValueKind.String)
                    throw new MapException($"region '{code}' has a border that is not a string");
                borders.Add(border.GetString()!);
            }
            listed.Add(borders);
        }

        var sets = listed.Select(_ => new HashSet<int>()).ToArray();
        for (int i = 0; i < codes.Count; i++)
        {
            foreach (string other in listed[i])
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
                    throw new MapException($"'{codes[i]}' borders '{codes[j]}' but not the other way round");

        return new RegionMap(codes.ToArray(), listed.Select(l => l.Select(c => index[c]).ToArray()).ToArray());
    }

    private static JsonElement Member(JsonElement parent, string name, JsonValueKind kind, string where)
    {
        if (parent.ValueKind != JsonValueKind.Object || !parent.TryGetProperty(name, out JsonElement value) || value.ValueKind != kind)
            throw new MapException($"{where} needs a '{name}' {kind.ToString().ToLowerInvariant()}");
        return value;
    }
}
