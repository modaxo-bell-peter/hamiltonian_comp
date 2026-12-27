defmodule Hamiltonian.LoaderTest do
  use ExUnit.Case, async: true

  alias Hamiltonian.Loader

  defp json(states), do: JSON.encode!(%{states: states})
  defp region(borders), do: %{name: "x", borders: borders}

  test "loads the supplied file with mutual borders" do
    graph = Support.usa()
    assert map_size(graph) == 49
    assert Enum.sort(graph["wdc"]) == ["md", "va"]

    for {a, borders} <- graph, b <- borders, do: assert(a in graph[b])
  end

  test "rejects bad input with a message" do
    for {input, expected} <- [
          {"{", "invalid JSON"},
          {"[]", "top-level"},
          {json(%{a: %{name: "A"}}), "needs"},
          {json(%{a: region([1])}), "must be strings"},
          {json(%{a: region(["zz"])}), "unknown border"},
          {json(%{a: region(["a"])}), "borders itself"},
          {json(%{a: region(["b"]), b: region([])}), "not mutual"}
        ] do
      assert {:error, message} = Loader.parse(input)
      assert message =~ expected
    end
  end

  test "reports a missing file" do
    assert {:error, "cannot read" <> _} = Loader.load("/nonexistent/states.json")
  end

  test "restrict drops outside borders and rejects unknown codes" do
    assert Loader.restrict(Support.usa(), ["wdc", "md"]) ==
             {:ok, %{"wdc" => ["md"], "md" => ["wdc"]}}

    assert {:error, message} = Loader.restrict(Support.usa(), ["wdc", "zz"])
    assert message =~ "zz"
  end
end
