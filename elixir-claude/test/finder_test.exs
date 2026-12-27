defmodule Tour.FinderTest do
  use ExUnit.Case, async: true

  import Tour.TestHelper
  alias Tour.{Finder, Loader}

  defp check(graph, start, workers \\ 2) do
    case Finder.find(graph, start, workers) do
      {:ok, path} ->
        assert valid_route?(graph, start, path), inspect({graph, start, path})
        true

      :none ->
        false
    end
  end

  test "solves the supplied problem" do
    assert check(us(), "wdc")
  end

  # Maine has one neighbour, so unless a route starts there it must end there.
  # From these regions that is impossible.
  @no_route ~w(ct ga ma nh ny ri vt)

  @tag timeout: 30_000
  test "answers correctly and quickly from every start region" do
    graph = us()

    for start <- Map.keys(graph) do
      assert {start, check(graph, start)} == {start, start not in @no_route}
    end
  end

  test "single region" do
    assert Finder.find(%{"a" => []}, "a") == {:ok, ["a"]}
  end

  test "disconnected regions have no route" do
    assert Finder.find(graph(~w(a b c), [{"a", "b"}]), "a") == :none
  end

  test "two dead ends have no route" do
    {:ok, graph} = Loader.restrict(us(), ~w(wdc md de va nc sc fl ga al))
    assert Finder.find(graph(~w(a b c), [{"a", "b"}, {"a", "c"}]), "a") == :none
    assert check(graph, "wdc") == brute_force?(graph, "wdc")
  end

  test "handles more regions than fit in a machine word" do
    names = Enum.map(1..150, &"r#{&1}")
    chain = names |> Enum.chunk_every(2, 1, :discard) |> Enum.map(&List.to_tuple/1)
    assert check(graph(names, chain), "r1")
    refute check(graph(names, chain), "r2")
  end

  test "agrees with brute force on random graphs" do
    :rand.seed(:exsss, {1, 2, 3})

    for _ <- 1..1500 do
      names = Enum.map(1..(1 + :rand.uniform(8)), &"v#{&1}")
      density = :rand.uniform()
      edges = for a <- names, b <- names, a < b, :rand.uniform() < density, do: {a, b}
      g = graph(names, edges)
      start = Enum.random(names)
      assert check(g, start, 1) == brute_force?(g, start), inspect({g, start})
    end
  end

  test "agrees with brute force on random sets of US regions" do
    :rand.seed(:exsss, {4, 5, 6})
    us = us()

    for _ <- 1..300 do
      # Grow a connected set so that routes are reasonably common.
      size = 2 + :rand.uniform(12)

      codes =
        Enum.reduce(2..size, [Enum.random(Map.keys(us))], fn _, set ->
          Enum.uniq([Enum.random(us[Enum.random(set)]) | set])
        end)

      {:ok, g} = Loader.restrict(us, codes)
      start = Enum.random(codes)
      assert check(g, start) == brute_force?(g, start), inspect({codes, start})
    end
  end

  @tag timeout: 60_000
  test "finishes on large random sets of US regions" do
    :rand.seed(:exsss, {7, 8, 9})
    us = us()

    for _ <- 1..200 do
      codes = Enum.take_random(Map.keys(us), 30 + :rand.uniform(18))
      {:ok, g} = Loader.restrict(us, ["wdc" | codes] |> Enum.uniq())
      check(g, "wdc")
    end
  end
end
