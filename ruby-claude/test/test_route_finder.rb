# frozen_string_literal: true

require "minitest/autorun"
require_relative "../loader"
require_relative "../route_finder"

class RouteFinderTest < Minitest::Test
  GRAPH = Loader.load(File.join(__dir__, "..", "states.json"))

  def graph_of(codes, edges)
    graph = codes.to_h { |code| [code, []] }
    edges.each do |a, b|
      graph[a] << b
      graph[b] << a
    end
    graph
  end

  # Checks all four conditions of the task.
  def assert_valid_route(graph, route, start:, regions: graph.keys)
    refute_nil route, "expected a route from #{start}"
    assert_equal start, route.first
    assert_equal regions.sort, route.sort
    route.each_cons(2) { |a, b| assert_includes graph[a], b, "#{a} does not border #{b}" }
  end

  # Exhaustive search with no pruning, as an independent oracle.
  def brute_force?(graph, current, left)
    left.empty? || graph[current].any? { |n| left.include?(n) && brute_force?(graph, n, left - [n]) }
  end

  [1, 4].each do |threads|
    define_method("test_supplied_data_with_#{threads}_threads") do
      route = RouteFinder.new(GRAPH, start: "wdc").find(threads: threads)
      assert_valid_route GRAPH, route, start: "wdc"
    end

    define_method("test_every_start_region_with_#{threads}_threads") do
      unsolvable = GRAPH.keys.reject do |start|
        route = RouteFinder.new(GRAPH, start: start).find(threads: threads)
        assert_valid_route GRAPH, route, start: start if route
        route
      end
      # Maine must come last, and New York is the only way into New England.
      # From Georgia, Florida or South Carolina becomes a second dead end.
      assert_equal %w[ct ga ma nh ny ri vt], unsolvable.sort
    end

    define_method("test_impossible_maps_with_#{threads}_threads") do
      star = graph_of(%w[a b c d], [%w[a b], %w[a c], %w[a d]])
      assert_nil RouteFinder.new(star, start: "a").find(threads: threads)
      split = graph_of(%w[a b c], [%w[a b]])
      assert_nil RouteFinder.new(split, start: "a").find(threads: threads)
    end

    define_method("test_agrees_with_brute_force_with_#{threads}_threads") do
      random = Random.new(1234)
      (threads == 1 ? 600 : 100).times do
        codes = (0...random.rand(1..9)).map { |i| "r#{i}" }
        density = random.rand
        graph = graph_of(codes, codes.combination(2).select { random.rand < density })
        route = RouteFinder.new(graph, start: "r0").find(threads: threads)
        if brute_force?(graph, "r0", codes - ["r0"])
          assert_valid_route graph, route, start: "r0"
        else
          assert_nil route, graph.inspect
        end
      end
    end
  end

  def test_subset_of_regions
    regions = %w[wa or id ca nv ut az]
    route = RouteFinder.new(GRAPH, start: "wa", regions: regions).find
    assert_valid_route GRAPH, route, start: "wa", regions: regions
  end

  def test_subset_without_a_route
    assert_nil RouteFinder.new(GRAPH, start: "wdc", regions: %w[wdc md ca]).find
  end

  def test_single_region
    assert_equal ["me"], RouteFinder.new(GRAPH, start: "me", regions: ["me"]).find
  end

  def test_more_regions_than_fit_in_a_machine_word
    codes = (0...100).map { |i| "n#{i}" }
    line = graph_of(codes, codes.each_cons(2).to_a)
    assert_equal codes, RouteFinder.new(line, start: "n0").find
  end

  def test_invalid_requests
    assert_raises(ArgumentError) { RouteFinder.new(GRAPH, start: "xx") }
    assert_raises(ArgumentError) { RouteFinder.new(GRAPH, start: "wdc", regions: ["md"]) }
    assert_raises(ArgumentError) { RouteFinder.new(GRAPH, start: "wdc", regions: %w[wdc zz]) }
    assert_raises(ArgumentError) { RouteFinder.new(GRAPH, start: "wdc").find(threads: 0) }
  end

  def test_workers_are_cleaned_up
    skip "fork unavailable" unless RouteFinder.parallel?

    RouteFinder.new(GRAPH, start: "wdc").find(threads: 4)
    assert_raises(Errno::ECHILD) { Process.wait }
  end
end
