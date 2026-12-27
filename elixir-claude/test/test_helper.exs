ExUnit.start()

defmodule Support do
  @moduledoc "Helpers shared by the tests, including an independent brute-force oracle."

  def states_file, do: Path.expand("../states.json", __DIR__)

  def usa do
    {:ok, graph} = Hamiltonian.Loader.load(states_file())
    graph
  end

  def graph(vertices, edges) do
    Enum.reduce(edges, Map.new(vertices, &{&1, []}), fn {a, b}, g ->
      g |> Map.update!(a, &[b | &1]) |> Map.update!(b, &[a | &1])
    end)
  end

  def valid_route?(graph, start, route) do
    hd(route) == start and
      Enum.sort(route) == Enum.sort(Map.keys(graph)) and
      route |> Enum.chunk_every(2, 1, :discard) |> Enum.all?(fn [a, b] -> b in graph[a] end)
  end

  # Plain exhaustive search with no pruning: only for small graphs.
  def brute?(graph, current, seen) do
    MapSet.size(seen) == map_size(graph) or
      Enum.any?(graph[current], fn n ->
        n not in seen and brute?(graph, n, MapSet.put(seen, n))
      end)
  end
end
