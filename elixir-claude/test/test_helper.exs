ExUnit.start()

defmodule Tour.TestHelper do
  @moduledoc "Route checking and a brute-force reference solver."

  @states Path.expand("../states.json", __DIR__)
  def states_file, do: @states

  def us do
    {:ok, graph} = Tour.Loader.load(@states)
    graph
  end

  def graph(vertices, edges) do
    Enum.reduce(edges, Map.new(vertices, &{&1, []}), fn {a, b}, g ->
      g |> Map.update!(a, &[b | &1]) |> Map.update!(b, &[a | &1])
    end)
  end

  def valid_route?(graph, start, path) do
    hd(path) == start and
      Enum.sort(path) == Enum.sort(Map.keys(graph)) and
      path |> Enum.chunk_every(2, 1, :discard) |> Enum.all?(fn [a, b] -> b in graph[a] end)
  end

  def brute_force?(graph, at, seen \\ MapSet.new()) do
    seen = MapSet.put(seen, at)

    MapSet.size(seen) == map_size(graph) or
      Enum.any?(graph[at], &(not MapSet.member?(seen, &1) and brute_force?(graph, &1, seen)))
  end
end
