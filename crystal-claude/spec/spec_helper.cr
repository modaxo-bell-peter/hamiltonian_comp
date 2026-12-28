require "spec"
require "../src/cli"

DATA_FILE = File.join(__DIR__, "..", "states.json")

# Builds a symmetric border table from pairs such as "a-b".
def graph(*edges, alone = [] of String) : Loader::Borders
  borders = Loader::Borders.new
  alone.each { |code| borders[code] = [] of String }
  edges.each do |edge|
    a, b = edge.split('-')
    (borders[a] ||= [] of String) << b
    (borders[b] ||= [] of String) << a
  end
  borders
end

# Checks every condition of the task, independently of the finder.
def assert_route(route, borders, start, regions = borders.keys, file = __FILE__, line = __LINE__)
  route = route.should_not(be_nil, file: file, line: line)
  route.first.should eq(start), file: file, line: line
  route.sort.should eq(regions.to_a.sort), file: file, line: line
  route.each_cons_pair do |a, b|
    borders[a].should contain(b), file: file, line: line
  end
end

# Exhaustive search with no pruning, as an oracle for small graphs.
def brute_force?(borders, current, regions, visited = Set{current}) : Bool
  return true if visited.size == regions.size
  borders[current].any? do |other|
    next false if visited.includes?(other) || !regions.includes?(other)
    visited << other
    found = brute_force?(borders, other, regions, visited)
    visited.delete(other)
    found
  end
end
