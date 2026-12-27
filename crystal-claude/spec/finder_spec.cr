require "./spec_helper"

# Exhaustive search with no pruning, as an independent referee.
private def brute_force?(map : Loader::Graph, here : Int32, seen : Set(Int32)) : Bool
  return true if seen.size == map.size
  map.neighbours[here].any? do |to|
    next false unless seen.add?(to)
    found = brute_force?(map, to, seen)
    seen.delete(to)
    found
  end
end

# A w by h grid, which always has a route from a corner.
private def grid(w : Int32, h : Int32) : Loader::Graph
  borders = Hash(String, Array(String)).new
  h.times do |y|
    w.times do |x|
      near = [{x - 1, y}, {x + 1, y}, {x, y - 1}, {x, y + 1}]
      borders["#{x}.#{y}"] = near.select { |(i, j)| 0 <= i < w && 0 <= j < h }.map { |(i, j)| "#{i}.#{j}" }
    end
  end
  Loader::Graph.new(borders)
end

describe Finder do
  map = Loader.load(MAP)

  it "solves the task" do
    assert_route(map, "wdc", Finder.find(map, "wdc"))
  end

  it "gives a valid answer from every start region" do
    map.codes.each do |start|
      if route = Finder.find(map, start)
        assert_route(map, start, route)
      end
    end
  end

  it "has to finish in Maine, which has a single neighbour" do
    Finder.find(map, "wdc").not_nil!.last.should eq("me")
  end

  it "solves a different list of regions" do
    new_england = map.restrict(["ny", "vt", "nh", "me", "ma", "ri", "ct"])
    assert_route(new_england, "ny", Finder.find(new_england, "ny"))
  end

  it "handles a single region" do
    Finder.find(Loader::Graph.new({"a" => [] of String}), "a").should eq(["a"])
  end

  it "says when there is no route" do
    Finder.find(graph("a-b", extra: ["c"]), "a").should be_nil # disconnected
    Finder.find(graph("a-b", "a-c", "a-d"), "a").should be_nil # star
    Finder.find(graph("a-b", "b-c"), "b").should be_nil        # start in the middle
    Finder.find(map.restrict(["wdc", "md", "me"]), "wdc").should be_nil
  end

  it "rejects an unknown start region" do
    expect_raises(Loader::Error, "unknown region 'zz'") { Finder.find(map, "zz") }
  end

  it "agrees with exhaustive search on random graphs" do
    random = Random.new(1234)
    3000.times do
      names = (0...random.rand(1..9)).map(&.to_s)
      density = random.rand(0.15..0.8)
      borders = names.to_h { |v| {v, [] of String} }
      names.each_combination(2) do |(a, b)|
        next unless random.next_float < density
        borders[a] << b
        borders[b] << a
      end

      small = Loader::Graph.new(borders)
      route = Finder.find(small, "0")
      route.nil?.should eq(!brute_force?(small, 0, Set{0}))
      assert_route(small, "0", route) if route
    end
  end

  # Sizes either side of each change of set representation.
  [{8, 8}, {13, 5}, {16, 8}, {43, 3}, {20, 10}].each do |(w, h)|
    it "handles a map of #{w * h} regions" do
      large = grid(w, h)
      assert_route(large, "0.0", Finder.find(large, "0.0"))
    end
  end

  it "finds that a large map has no route" do
    cut = grid(20, 10)
    keep = cut.codes.reject { |c| c.starts_with?("10.") }
    Finder.find(cut.restrict(keep), "0.0").should be_nil
  end
end
