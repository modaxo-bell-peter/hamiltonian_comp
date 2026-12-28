require "./spec_helper"

describe Finder do
  usa = Loader.load(DATA_FILE)

  it "finds a route through the whole map from the District of Columbia" do
    usa.size.should eq 49
    assert_route(Finder.find(usa, "wdc"), usa, "wdc")
  end

  it "gives a correct answer from every start region" do
    # Maine has a single border, so it must be an end of any route. These
    # starts have none.
    impossible = %w[ct ga ma nh ny ri vt]

    usa.each_key do |start|
      route = Finder.find(usa, start)
      if impossible.includes?(start)
        route.should be_nil
      else
        assert_route(route, usa, start)
      end
    end
  end

  it "handles a different list of regions" do
    west = %w[wa or ca id nv ut az]
    assert_route(Finder.find(usa, "wa", west), usa, "wa", west)
  end

  it "ignores borders leading outside the list" do
    # Without md, the only way out of wdc is va.
    Finder.find(usa, "wdc", %w[wdc va wv md]).should_not be_nil
    Finder.find(usa, "wdc", %w[wdc va wv]).should eq %w[wdc va wv]
  end

  it "reports no route for a disconnected list" do
    Finder.find(usa, "wdc", %w[wdc md me]).should be_nil
  end

  it "reports no route when there are two dead ends" do
    Finder.find(graph("a-b", "a-c", "a-d"), "a").should be_nil
  end

  it "handles a single region" do
    Finder.find(usa, "me", %w[me]).should eq %w[me]
  end

  it "ignores repeated regions in the list" do
    Finder.find(usa, "me", %w[me nh me]).should eq %w[me nh]
  end

  it "rejects an unknown region or a start outside the list" do
    expect_raises(ArgumentError, "unknown region: zz") { Finder.find(usa, "wdc", %w[wdc zz]) }
    expect_raises(ArgumentError, "start wdc") { Finder.find(usa, "wdc", %w[md va]) }
    expect_raises(ArgumentError, "start zz") { Finder.find(usa, "zz") }
  end

  it "is not limited to 64 or 128 regions" do
    line = Array.new(1000, &.to_s)
    borders = graph(alone: line)
    line.each_cons_pair do |a, b|
      borders[a] << b
      borders[b] << a
    end
    Finder.find(borders, "0").should eq line
  end

  it "agrees with exhaustive search on random graphs" do
    random = Random.new(1234)
    outcomes = {true => 0, false => 0}

    3000.times do
      codes = Array.new(random.rand(1..9), &.to_s)
      density = random.rand(0.15..0.7)
      borders = graph(alone: codes)
      codes.each_combination(2) do |(a, b)|
        next unless random.next_float < density
        borders[a] << b
        borders[b] << a
      end
      regions = codes.sample(random.rand(1..codes.size), random)
      start = regions.sample(random)

      route = Finder.find(borders, start, regions)
      expected = brute_force?(borders, start, regions.to_set)
      (!route.nil?).should eq expected
      assert_route(route, borders, start, regions) if expected
      outcomes[expected] += 1
    end

    # Guard against the generator only producing one kind of case.
    outcomes.values.min.should be > 500
  end

  it "finishes quickly for random connected parts of the map" do
    random = Random.new(99)
    elapsed = Time.measure do
      500.times do
        regions = [usa.keys.sample(random)]
        size = random.rand(2..usa.size)
        while regions.size < size
          regions |= [usa[regions.sample(random)].sample(random)]
        end
        start = regions.sample(random)
        if route = Finder.find(usa, start, regions)
          assert_route(route, usa, start, regions)
        end
      end
    end
    elapsed.should be < 30.seconds
  end
end
