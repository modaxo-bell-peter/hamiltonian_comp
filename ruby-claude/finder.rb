# frozen_string_literal: true

# Finds a Hamiltonian path: a route from a given start which visits every
# region of interest exactly once.
#
# Depth-first search over sets of regions held as Integer bitmasks (a single
# machine word for up to 62 regions, and transparently a bignum beyond that):
#
# * Warnsdorff ordering: try the neighbour with the fewest onward moves first.
# * Pruning: abandon a partial route once the unvisited regions provably
#   cannot be walked in one pass (see #feasible?).
# * Memoisation: never search the same (position, unvisited set) twice.
#
# The search is exhaustive, so a nil result means that no route exists.
class Finder
  # graph:   Hash of code => neighbouring codes (symmetric).
  # regions: codes to visit; borders leading outside this set are ignored.
  def initialize(graph, regions = graph.keys)
    @codes = regions.uniq
    @index = @codes.each_with_index.to_h
    unknown = @codes.reject { graph.key?(it) }
    raise ArgumentError, "unknown region: #{unknown.join(', ')}" unless unknown.empty?

    @adjacent = @codes.map { |code| graph[code].filter_map { @index[it] }.freeze }
    @masks = @adjacent.map { |list| list.sum { 1 << it } }
  end

  # Returns the route as an Array of codes, or nil if there is none.
  def route(start)
    first = @index.fetch(start) { raise ArgumentError, "start #{start.inspect} is not a region of interest" }
    @failed = {}
    @path = [first]
    @order = Array.new(@codes.size)
    @low = Array.new(@codes.size)
    search(first, ((1 << @codes.size) - 1) ^ (1 << first)) ? @path.map { @codes[it] } : nil
  end

  private

  def search(current, free)
    return true if free.zero?

    key = free * @codes.size + current
    return false if @failed.key?(key) || !feasible?(current, free)

    moves(current, free).each do |move|
      @path.push(move)
      return true if search(move, free ^ (1 << move))

      @path.pop
    end
    @failed[key] = true
    false
  end

  def moves(current, free)
    # The index is packed into the low bits to break ties deterministically.
    size = @codes.size
    @adjacent[current]
      .filter_map { onward(it, free) * size + it if free[it] == 1 }
      .sort!
      .map! { it % size }
  end

  def onward(region, free)
    bits = @masks[region] & free
    count = 0
    while bits != 0
      bits &= bits - 1
      count += 1
    end
    count
  end

  # A single depth-first traversal (Tarjan's articulation points) from the
  # current position through the unvisited regions. A group of regions which
  # hangs off the rest by one region can be entered but never left, so the
  # route must end inside it. Hence two disjoint such groups are fatal, as is
  # an unreachable region, or the current position separating what remains.
  def feasible?(current, free)
    @order.fill(nil)
    @order[current] = @low[current] = 0
    @count = 1
    @free = free
    first = @adjacent[current].find { free[it] == 1 }
    return false unless first && visit(first, current) != nil

    @count == onward_total(free) + 1
  end

  def onward_total(free)
    total = 0
    while free != 0
      free &= free - 1
      total += 1
    end
    total
  end

  # Returns whether the subtree at +node+ contains a hanging group, or nil if
  # two disjoint ones were found.
  def visit(node, root)
    order = @order
    low = @low
    depth = order[node] = low[node] = @count
    @count += 1
    hanging = false
    @adjacent[node].each do |other|
      next unless other == root || @free[other] == 1

      if (seen = order[other])
        low[node] = seen if seen < low[node]
        next
      end

      below = visit(other, root)
      return nil if below.nil?

      low[node] = low[other] if low[other] < low[node]
      next unless below || low[other] >= depth

      return nil if hanging

      hanging = true
    end
    hanging
  end
end
