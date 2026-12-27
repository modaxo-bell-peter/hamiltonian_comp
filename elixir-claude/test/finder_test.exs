defmodule Hamiltonian.FinderTest do
  use ExUnit.Case, async: true

  alias Hamiltonian.{Finder, Loader}
  import Support

  @threads [1, 4]

  defp assert_route(graph, start, threads) do
    assert {:ok, route} = Finder.find(graph, start, threads)
    assert valid_route?(graph, start, route)
    route
  end

  for threads <- @threads do
    test "tours the supplied map from wdc (#{threads} threads)" do
      assert length(assert_route(usa(), "wdc", unquote(threads))) == 49
    end

    test "every start region gets a valid answer (#{threads} threads)" do
      usa = usa()

      results =
        for start <- Map.keys(usa) do
          case Finder.find(usa, start, unquote(threads)) do
            {:ok, route} ->
              assert valid_route?(usa, start, route), "bad route from #{start}"
              :route

            :none ->
              :none
          end
        end

      assert :route in results
    end

    test "New York splits the map, so no route starts there (#{threads} threads)" do
      assert Finder.find(usa(), "ny", unquote(threads)) == :none
    end

    test "works on a subset of regions (#{threads} threads)" do
      {:ok, west} = Loader.restrict(usa(), ~w(wa or ca id nv ut az))
      assert_route(west, "wa", unquote(threads))
    end

    test "agrees with brute force on random graphs (#{threads} threads)" do
      :rand.seed(:exsss, {1, 2, 3})

      for _ <- 1..1500 do
        n = 1 + :rand.uniform(8)
        p = 0.15 + :rand.uniform() * 0.5
        edges = for a <- 1..n, b <- 1..n, a < b, :rand.uniform() < p, do: {a, b}
        g = graph(1..n, edges)
        expected = brute?(g, 1, MapSet.new([1]))

        case Finder.find(g, 1, unquote(threads)) do
          {:ok, route} -> assert expected and valid_route?(g, 1, route), inspect(g)
          :none -> refute expected, inspect(g)
        end
      end
    end

    # The pruning cannot reject this at once, so it exercises backtracking and
    # the memo: K(6,8) is biconnected but too unbalanced to have a path.
    test "proves there is no route by exhaustive search (#{threads} threads)" do
      g = graph(1..14, for(a <- 1..6, b <- 7..14, do: {a, b}))
      assert Finder.find(g, 1, unquote(threads)) == :none
    end

    test "handles graphs wider than a machine word (#{threads} threads)" do
      # A 10 x 10 grid: 100 vertices.
      edges =
        for(r <- 0..9, c <- 0..8, do: {r * 10 + c, r * 10 + c + 1}) ++
          for r <- 0..8, c <- 0..9, do: {r * 10 + c, r * 10 + c + 10}

      assert_route(graph(0..99, edges), 0, unquote(threads))
    end
  end

  test "a single region is a complete tour" do
    assert Finder.find(%{"a" => []}, "a") == {:ok, ["a"]}
  end

  test "disconnected regions have no route" do
    {:ok, apart} = Loader.restrict(usa(), ~w(wdc md me))
    assert Finder.find(apart, "wdc") == :none
  end

  test "one thread searches in the calling process, without spawning" do
    parent = self()
    :erlang.trace(parent, true, [:procs, {:tracer, spawn_link(fn -> relay(parent) end)}])
    Finder.find(usa(), "wdc", 1)
    :erlang.trace(parent, false, [:procs])
    refute_receive {:traced, {:trace, _, :spawn, _, _}}, 100
  end

  defp relay(to) do
    receive do
      message -> send(to, {:traced, message})
    end

    relay(to)
  end
end
