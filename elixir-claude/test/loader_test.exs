defmodule Tour.LoaderTest do
  use ExUnit.Case, async: true

  alias Tour.Loader

  defp json(states), do: JSON.encode!(%{"states" => states})
  defp region(borders), do: %{"name" => "x", "borders" => borders}

  test "loads the supplied data" do
    graph = Tour.TestHelper.us()
    assert map_size(graph) == 49
    assert Enum.sort(graph["wdc"]) == ["md", "va"]
  end

  test "reports a missing file" do
    assert {:error, "cannot read" <> _} = Loader.load("/no/such/file")
  end

  test "rejects malformed input" do
    for {text, expected} <- [
          {"{", "invalid JSON"},
          {"[]", "expected an object"},
          {~s({"states": []}), "expected an object"},
          {json(%{"a" => %{"borders" => []}}), "needs a string"},
          {json(%{"a" => region("b")}), "needs a string"},
          {json(%{"a" => region([1])}), "must be strings"},
          {json(%{"" => region([])}), "empty region code"},
          {json(%{"a" => region(["a"])}), "borders itself"},
          {json(%{"a" => region(["b", "b"]), "b" => region(["a"])}), "twice"},
          {json(%{"a" => region(["z"])}), "unknown region"},
          {json(%{"a" => region(["b"]), "b" => region([])}), "not mutual"}
        ] do
      assert {:error, message} = Loader.parse(text), text
      assert message =~ expected
    end
  end

  test "restrict keeps only borders within the chosen regions" do
    assert {:ok, graph} = Loader.restrict(Tour.TestHelper.us(), ["wdc", "md", "de"])
    assert graph == %{"wdc" => ["md"], "md" => ["de", "wdc"], "de" => ["md"]}
  end

  test "restrict rejects unknown codes" do
    assert {:error, message} = Loader.restrict(Tour.TestHelper.us(), ["wdc", "zz"])
    assert message =~ "zz"
  end
end
