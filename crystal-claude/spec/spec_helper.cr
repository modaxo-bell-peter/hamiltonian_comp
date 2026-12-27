require "spec"
require "../src/cli"

include Hamiltonian

STATES = Loader.load(Hamiltonian::CLI::DEFAULT_FILE)

# Builds a map from a list of borders, with regions named "0", "1", ...
def graph(size : Int32, edges : Enumerable({Int32, Int32})) : RegionMap
  neighbours = Array.new(size) { [] of Int32 }
  edges.each do |(a, b)|
    neighbours[a] << b
    neighbours[b] << a
  end
  RegionMap.new(Array.new(size, &.to_s), neighbours)
end

# Fails unless `route` visits every region of `map` exactly once from `start`.
def assert_route(map : RegionMap, start : String, route : Array(String)?)
  route = route.should_not be_nil
  route.first.should eq(start)
  route.sort.should eq(map.codes.sort)
  route.each_cons_pair { |a, b| map.adjacent?(a, b).should be_true }
end
