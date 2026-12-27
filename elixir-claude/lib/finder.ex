defmodule Hamiltonian.Finder do
  @moduledoc """
  Finds a Hamiltonian path from a given start in an undirected graph.

  Each vertex is a single bit, so a set of vertices is an integer and set
  operations are bit operations (on a 64-bit BEAM, up to 59 vertices need no
  heap allocation; larger graphs transparently use big integers).

  The search is a depth-first backtracking search with:

    * pruning on the block-cut tree of what is left to visit (see `viable?/3`);
    * Warnsdorff ordering: try the most constrained neighbour first;
    * memoisation, in an ETS table shared by all workers, of positions
      `{current, unvisited}` already proven to be dead ends.

  With more than one thread the top of the search tree is split into
  independent subtrees, searched by separate BEAM processes. The first route
  found wins and the remaining workers are killed.
  """

  import Bitwise

  # Bounds the memory used by the dead-end table on very hard inputs.
  @memo_limit 2_000_000
  # Subtrees per thread: enough that one hard subtree does not idle the others.
  @split_factor 16

  @doc """
  Returns `{:ok, route}` or `:none`. `graph` is `%{vertex => [neighbours]}` and
  must be symmetric; `start` must be one of its keys.
  """
  def find(graph, start, threads \\ 1) when is_map_key(graph, start) and threads >= 1 do
    names = graph |> Map.keys() |> Enum.sort()
    bits = names |> Enum.with_index() |> Map.new(fn {name, i} -> {name, 1 <<< i} end)

    adj =
      Map.new(graph, fn {name, borders} ->
        {bits[name], Enum.reduce(borders, 0, &(bits[&1] ||| &2))}
      end)

    first = bits[start]
    rest = (1 <<< length(names)) - 1 - first
    memo = :ets.new(:dead_ends, [:set, :public, read_concurrency: true, write_concurrency: true])

    try do
      result =
        cond do
          not viable?(adj, first, rest) -> nil
          threads == 1 -> search(adj, memo, first, rest, [first])
          true -> parallel(adj, memo, {first, rest, [first]}, threads)
        end

      case result do
        nil ->
          :none

        path ->
          by_bit = Map.new(bits, fn {name, bit} -> {bit, name} end)
          {:ok, path |> Enum.reverse() |> Enum.map(&by_bit[&1])}
      end
    after
      :ets.delete(memo)
    end
  end

  # Returns the path (most recent vertex first), or nil if there is none.
  defp search(_adj, _memo, _current, 0, path), do: path

  defp search(adj, memo, current, unvisited, path) do
    key = {current, unvisited}

    if :ets.member(memo, key) do
      nil
    else
      found =
        adj
        |> moves(current, unvisited)
        |> Enum.find_value(fn next ->
          rest = bxor(unvisited, next)

          if viable?(adj, next, rest),
            do: search(adj, memo, next, rest, [next | path])
        end)

      if !found and :ets.info(memo, :size) < @memo_limit, do: :ets.insert(memo, {key})
      found
    end
  end

  # Unvisited neighbours of `current`, fewest onward moves first.
  defp moves(adj, current, unvisited) do
    adj
    |> Map.fetch!(current)
    |> band(unvisited)
    |> split_bits()
    |> Enum.sort_by(&count(band(Map.fetch!(adj, &1), unvisited), 0))
  end

  defp split_bits(0), do: []

  defp split_bits(set) do
    low = set &&& -set
    [low | split_bits(bxor(set, low))]
  end

  defp count(0, n), do: n
  defp count(set, n), do: count(set &&& set - 1, n + 1)

  # Can a Hamiltonian path starting at `current` still cover `unvisited`?
  #
  # Necessary conditions, on the graph induced by `unvisited` plus `current`:
  # it is connected, and its tree of biconnected blocks is a single chain with
  # `current` inside an end block (not at a cut vertex). This also rejects two
  # or more dead ends. One depth-first traversal from `current` checks it all:
  # the root must have one child, and there may be at most one far leaf block.
  defp viable?(_adj, _current, 0), do: true

  defp viable?(adj, current, unvisited) do
    all = unvisited ||| current
    neighbours = Map.fetch!(adj, current) &&& unvisited
    child = neighbours &&& -neighbours

    child != 0 and
      case walk(adj, all, child, current ||| child) do
        # Everything must be reached through the root's first child.
        {seen, _reach, _cut?, leaves} -> seen == all and leaves <= 1
      end
  end

  # Depth-first traversal of the subtree rooted at `v`. Returns
  # {seen, union of the subtree's neighbourhoods, subtree has a cut?, leaf blocks}.
  defp walk(adj, all, v, seen) do
    neighbours = Map.fetch!(adj, v) &&& all
    children(adj, all, v, neighbours, seen, neighbours, false, 0)
  end

  defp children(adj, all, v, neighbours, seen, reach, cut?, leaves) do
    case neighbours &&& bnot(seen) do
      0 ->
        {seen, reach, cut?, leaves}

      pending ->
        child = pending &&& -pending

        {after_child, child_reach, child_cut?, child_leaves} =
          walk(adj, all, child, seen ||| child)

        subtree = bxor(after_child, seen)
        # `v` separates this subtree if none of its edges bypass `v`.
        separates? = (child_reach &&& bnot(subtree ||| v)) == 0
        new_leaf = if separates? and not child_cut?, do: 1, else: 0

        children(
          adj,
          all,
          v,
          neighbours,
          after_child,
          reach ||| child_reach,
          cut? or child_cut? or separates?,
          leaves + child_leaves + new_leaf
        )
    end
  end

  defp parallel(adj, memo, root, threads) do
    case split(adj, [root], threads * @split_factor) do
      {:found, path} ->
        path

      {:frontier, subtrees} ->
        subtrees
        |> Task.async_stream(
          fn {current, unvisited, path} -> search(adj, memo, current, unvisited, path) end,
          max_concurrency: threads,
          ordered: false,
          timeout: :infinity
        )
        # Halting the stream early shuts down the workers still running.
        |> Enum.find_value(fn {:ok, path} -> path end)
    end
  end

  # Expands the search tree a level at a time until it has `target` subtrees.
  defp split(_adj, frontier, target) when frontier == [] or length(frontier) >= target,
    do: {:frontier, frontier}

  defp split(adj, frontier, target) do
    case Enum.find(frontier, fn {_, unvisited, _} -> unvisited == 0 end) do
      {_, _, path} ->
        {:found, path}

      nil ->
        next_level =
          for {current, unvisited, path} <- frontier,
              next <- moves(adj, current, unvisited),
              rest = bxor(unvisited, next),
              viable?(adj, next, rest),
              do: {next, rest, [next | path]}

        split(adj, next_level, target)
    end
  end
end
