require "./spec_helper"

# An obviously correct, unpruned search to compare against.
private def brute_force?(map : RegionMap, at : Int32, seen : Set(Int32)) : Bool
  return true if seen.size == map.size
  map.neighbours[at].any? do |nxt|
    next false unless seen.add?(nxt)
    found = brute_force?(map, nxt, seen)
    seen.delete(nxt)
    found
  end
end

private def path_edges(size)
  (0...size - 1).map { |i| {i, i + 1} }
end

private def grid(width, height)
  edges = [] of {Int32, Int32}
  height.times do |y|
    width.times do |x|
      i = y * width + x
      edges << {i, i + 1} if x + 1 < width
      edges << {i, i + width} if y + 1 < height
    end
  end
  graph(width * height, edges)
end

# The default thread count, and a parallel one.
[1, 4].each do |threads|
  describe "Finder with #{threads} thread(s)" do
    it "finds a route from wdc through the whole map" do
      assert_route(STATES, "wdc", Finder.new(STATES, threads).find("wdc"))
    end

    it "answers correctly and quickly from every start region" do
      finder = Finder.new(STATES, threads)
      began = Time.instant
      found = STATES.codes.count do |start|
        route = finder.find(start)
        assert_route(STATES, start, route) if route
        !route.nil?
      end
      found.should be > 0
      (Time.instant - began).should be < 20.seconds
    end

    it "agrees with brute force on random maps" do
      random = Random.new(1234)
      outcomes = Set(Bool).new
      400.times do
        size = random.rand(1..9)
        density = random.rand(0.15..0.8)
        edges = [] of {Int32, Int32}
        size.times { |a| (a + 1...size).each { |b| edges << {a, b} if random.next_float < density } }
        map = graph(size, edges)
        start = random.rand(size)

        expected = brute_force?(map, start, Set{start})
        route = Finder.new(map, threads).find(start.to_s)
        (!route.nil?).should eq(expected), "size #{size}, start #{start}, edges #{edges}"
        assert_route(map, start.to_s, route) if route
        outcomes << expected
      end
      outcomes.size.should eq(2)
    end

    it "handles other lists of regions" do
      map = STATES.restrict(["me", "nh", "vt", "ma", "ct", "ri", "ny"])
      assert_route(map, "ny", Finder.new(map, threads).find("ny"))
    end

    it "handles a single region" do
      map = STATES.restrict(["wdc"])
      Finder.new(map, threads).find("wdc").should eq(["wdc"])
    end

    it "reports no route for disconnected regions" do
      Finder.new(STATES.restrict(["wdc", "me"]), threads).find("wdc").should be_nil
    end

    it "reports no route with two dead ends" do
      map = graph(4, [{0, 1}, {1, 2}, {1, 3}])
      Finder.new(map, threads).find("0").should be_nil
    end

    it "reports no route after an exhaustive search" do
      # A 5x5 grid has no such path from a square of the minority colour.
      Finder.new(grid(5, 5), threads).find("1").should be_nil
    end

    # These sizes cover each of the three set representations and their edges.
    {63, 64, 65, 127, 128, 129, 200}.each do |size|
      it "handles #{size} regions" do
        map = graph(size, path_edges(size))
        finder = Finder.new(map, threads)
        assert_route(map, "0", finder.find("0"))
        finder.find("1").should be_nil
      end
    end

    it "searches a large grid" do
      map = grid(15, 10)
      assert_route(map, "0", Finder.new(map, threads).find("0"))
    end
  end
end

describe Finder do
  it "rejects a thread count below one" do
    expect_raises(ArgumentError) { Finder.new(STATES, 0) }
  end

  it "rejects an unknown start" do
    expect_raises(LoadError) { Finder.new(STATES).find("zz") }
  end
end
