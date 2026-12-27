# frozen_string_literal: true

require "minitest/autorun"
require_relative "../loader"
require_relative "../finder"

DATA_FILE = File.expand_path("../states.json", __dir__)

def assert_route(graph, regions, start, route)
  refute_nil route, "expected a route from #{start}"
  assert_equal start, route.first
  assert_equal regions.sort, route.sort, "every region exactly once"
  route.each_cons(2) { |a, b| assert_includes graph[a], b, "#{a} does not border #{b}" }
end

# Builds a symmetric graph from "a-b" style edges.
def graph_of(*edges, nodes: [])
  graph = nodes.to_h { [it, []] }
  edges.each do |edge|
    a, b = edge.split("-")
    (graph[a] ||= []) << b
    (graph[b] ||= []) << a
  end
  graph
end
