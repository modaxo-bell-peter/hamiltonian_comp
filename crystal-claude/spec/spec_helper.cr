require "spec"
require "../src/cli"

ROOT = Path[__DIR__].parent.to_s
MAP  = File.join(ROOT, "states.json")

# Builds a graph from "a-b" edges, plus any isolated vertices.
def graph(*edges : String, extra = [] of String) : Loader::Graph
  borders = Hash(String, Array(String)).new
  extra.each { |v| borders[v] ||= [] of String }
  edges.each do |edge|
    a, b = edge.split('-')
    (borders[a] ||= [] of String) << b
    (borders[b] ||= [] of String) << a
  end
  Loader::Graph.new(borders)
end

# Checks all four conditions of the task.
def assert_route(graph : Loader::Graph, start : String, route : Array(String)?, file = __FILE__, line = __LINE__)
  route = route.should_not(be_nil, file: file, line: line)
  route.first.should eq(start), file: file, line: line
  route.sort.should eq(graph.codes.sort), file: file, line: line
  route.each_cons_pair do |a, b|
    graph.neighbours[graph.index(a)].includes?(graph.index(b)).should be_true, file: file, line: line
  end
end
