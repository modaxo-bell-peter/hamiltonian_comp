# frozen_string_literal: true

require_relative "helper"

class FinderTest < Minitest::Test
  MAP = Loader.load(DATA_FILE)

  def test_full_map_from_dc
    assert_route MAP, MAP.keys, "wdc", Finder.new(MAP).route("wdc")
  end

  # Maine has one neighbour, so it can only be an endpoint: from any other
  # start the route must finish there.
  def test_every_start_region
    finder = Finder.new(MAP)
    MAP.each_key do |start|
      route = finder.route(start)
      next unless route

      assert_route MAP, MAP.keys, start, route
      assert_equal "me", route.last unless start == "me"
    end
  end

  def test_region_subset
    regions = %w[wdc md va wv pa de nj ny]
    assert_route MAP, regions, "wdc", Finder.new(MAP, regions).route("wdc")
  end

  def test_disconnected_subset_has_no_route
    assert_nil Finder.new(MAP, %w[wdc md ca]).route("wdc")
  end

  def test_two_dead_ends_have_no_route
    assert_nil Finder.new(graph_of("s-a", "a-x", "a-y")).route("s")
  end

  def test_start_that_splits_the_map_has_no_route
    assert_nil Finder.new(graph_of("a-s", "s-b")).route("s")
  end

  # Two triangles hanging from a hub: no leaves, but still impossible.
  def test_two_hanging_groups_have_no_route
    graph = graph_of("s-h", "h-a", "h-b", "a-b", "h-c", "h-d", "c-d")
    assert_nil Finder.new(graph).route("s")
  end

  def test_single_region
    assert_equal ["wdc"], Finder.new(MAP, ["wdc"]).route("wdc")
  end

  def test_rejects_unknown_and_excluded_regions
    assert_raises(ArgumentError) { Finder.new(MAP, %w[wdc zz]) }
    assert_raises(ArgumentError) { Finder.new(MAP, %w[md va]).route("wdc") }
  end

  def test_more_regions_than_a_machine_word
    codes = (0...100).map(&:to_s)
    graph = graph_of(*codes.each_cons(2).map { it.join("-") })
    assert_equal codes, Finder.new(graph).route("0")
  end

  # Compare with brute force on many small graphs, so that the pruning is
  # shown never to discard a real route.
  def test_agrees_with_brute_force
    random = Random.new(1234)
    3000.times do
      nodes = ("a".."h").first(random.rand(1..8))
      density = random.rand
      edges = nodes.combination(2).select { random.rand < density }.map { it.join("-") }
      graph = graph_of(*edges, nodes: nodes)
      route = Finder.new(graph).route("a")

      expected = nodes.drop(1).permutation.any? do |rest|
        ["a", *rest].each_cons(2).all? { |x, y| graph[x].include?(y) }
      end
      assert_equal expected, !route.nil?, "edges: #{edges}"
      assert_route graph, nodes, "a", route if route
    end
  end
end
