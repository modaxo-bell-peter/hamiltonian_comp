defmodule Tour.Finder do
  @moduledoc """
  Finds a Hamiltonian path from a given start: a route visiting every region once.

  The search is an exhaustive depth-first search, so `:none` is a proof that no
  route exists. Sets of regions are bitmasks held in Elixir's integers, which
  have no size limit.

    * A position is abandoned unless the current region plus the unvisited ones
      could still form a path: they must be connected, and their biconnected
      blocks must form a chain with the current region at one end.
    * Moves to regions with the fewest onward borders are tried first.
    * Positions already shown to fail are remembered.

  Search time depends heavily on how ties between moves are broken, so one
  process per scheduler searches with its own tie-break order. The first to
  finish wins and the rest are killed.
  """

  import Bitwise

  @spec find(Tour.Loader.graph(), String.t(), pos_integer) :: {:ok, [String.t()]} | :none
  def find(graph, start, workers \\ System.schedulers_online()) do
    codes = graph |> Map.keys() |> Enum.sort()
    index = codes |> Enum.with_index() |> Map.new()
    first = Map.fetch!(index, start)
    neighbours = Enum.map(codes, fn code -> Enum.map(graph[code], &Map.fetch!(index, &1)) end)

    case race(neighbours, first, workers) do
      nil -> :none
      path -> {:ok, Enum.map(path, &Enum.at(codes, &1))}
    end
  end

  defp race(neighbours, first, 1), do: search(neighbours, first, 0)

  defp race(neighbours, first, workers) do
    0..(workers - 1)
    |> Task.async_stream(&search(neighbours, first, &1),
      max_concurrency: workers,
      ordered: false,
      timeout: :infinity
    )
    |> Enum.take(1)
    |> then(fn [{:ok, result}] -> result end)
  end

  # Returns a list of vertex numbers, or nil if there is no route.
  defp search(neighbours, first, seed) do
    n = length(neighbours)
    adj = neighbours |> Enum.map(&reorder(&1, seed)) |> List.to_tuple()
    remaining = bxor((1 <<< n) - 1, 1 <<< first)

    case extend(adj, first, remaining, n - 1, MapSet.new()) do
      {:found, path} -> path
      {:failed, _} -> nil
    end
  end

  # The order of a neighbour list is the tie-break between equally good moves.
  defp reorder(list, 0), do: list
  defp reorder(list, 1), do: Enum.reverse(list)
  defp reorder(list, seed), do: Enum.sort_by(list, &:erlang.phash2({seed, &1}))

  # `at` is the current vertex, `left` the unvisited set, `count` its size.
  defp extend(_adj, at, _left, 0, _failed), do: {:found, [at]}

  defp extend(adj, at, left, count, failed) do
    key = {at, left}

    if MapSet.member?(failed, key) or not viable?(adj, at, left, count) do
      {:failed, failed}
    else
      case try_moves(adj, moves(adj, at, left), left, count, failed) do
        {:found, path} -> {:found, [at | path]}
        {:failed, failed} -> {:failed, MapSet.put(failed, key)}
      end
    end
  end

  defp try_moves(_adj, [], _left, _count, failed), do: {:failed, failed}

  defp try_moves(adj, [{_, next} | rest], left, count, failed) do
    case extend(adj, next, bxor(left, 1 <<< next), count - 1, failed) do
      {:failed, failed} -> try_moves(adj, rest, left, count, failed)
      found -> found
    end
  end

  defp moves(adj, at, left) do
    for(v <- elem(adj, at), member?(left, v), do: {degree(elem(adj, v), left, 0), v})
    |> Enum.sort_by(&elem(&1, 0))
  end

  defp degree([], _set, total), do: total

  defp degree([v | rest], set, total),
    do: degree(rest, set, if(member?(set, v), do: total + 1, else: total))

  defp member?(set, v), do: (set &&& 1 <<< v) != 0

  # Can a path starting at `at` possibly cover all of `left`? One depth-first
  # walk (Tarjan's articulation point algorithm) answers two questions:
  #
  #   * does removing `at` leave `left` connected? If so, the walk from a single
  #     neighbour reaches all of it;
  #   * how many blocks hang at the far end? A block cut off by one vertex, with
  #     nothing cut off beyond it, can only be where the path ends, so there
  #     must be no more than one.
  defp viable?(adj, at, left, count) do
    case Enum.find(elem(adj, at), &member?(left, &1)) do
      nil ->
        false

      root ->
        # disc holds discovery times; 0 means not yet visited.
        disc = put_elem(Tuple.duplicate(0, tuple_size(adj)), at, 1)
        {_low, _disc, time, ends} = walk(adj, root, left ||| 1 <<< at, disc, 1)
        time == count + 1 and ends <= 1
    end
  end

  # Returns {low link, disc, clock, number of end blocks below v}.
  defp walk(adj, v, set, disc, time) do
    time = time + 1
    visit(elem(adj, v), adj, set, time, {time, put_elem(disc, v, time), time, 0})
  end

  defp visit([], _adj, _set, _entered, acc), do: acc

  defp visit([w | rest], adj, set, entered, {low, disc, time, ends} = acc) do
    acc =
      cond do
        not member?(set, w) ->
          acc

        elem(disc, w) > 0 ->
          {min(low, elem(disc, w)), disc, time, ends}

        true ->
          {w_low, disc, time, below} = walk(adj, w, set, disc, time)
          # v separates w's subtree; with no end block further down, this is one.
          below = if w_low >= entered and below == 0, do: 1, else: below
          {min(low, w_low), disc, time, ends + below}
      end

    visit(rest, adj, set, entered, acc)
  end
end
