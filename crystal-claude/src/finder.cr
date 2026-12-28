# Finds a Hamiltonian path: a route from a start region that visits every region
# of interest exactly once.
module Finder
  # Returns the route, or nil if none exists.
  #
  # `borders` must be symmetric. Borders leading outside `regions` are ignored.
  # Raises ArgumentError if `start` or any of `regions` is not usable.
  def self.find(borders : Hash(String, Array(String)), start : String,
                regions : Enumerable(String) = borders.keys) : Array(String)?
    codes = regions.to_a.uniq
    index = {} of String => Int32
    codes.each_with_index do |code, i|
      raise ArgumentError.new("unknown region: #{code}") unless borders.has_key?(code)
      index[code] = i
    end
    first = index[start]? ||
            raise ArgumentError.new("start #{start} is not among the regions")

    graph = codes.map { |code| borders[code].compact_map { |other| index[other]? } }
    Search.new(graph).run(first).try &.map { |i| codes[i] }
  end

  # Depth-first search over region indices. All working storage is allocated
  # once, so the search itself does not allocate.
  private class Search
    def initialize(@graph : Array(Array(Int32)))
      size = @graph.size
      @visited = Array(Bool).new(size, false)
      @path = Array(Int32).new(size)
      # Number of unvisited neighbours of each region.
      @free = Array(Int32).new(size) { |i| @graph[i].size }

      # Scratch space for `completable?`. A region has been seen by the current
      # check if its discovery number is greater than `@base`, which saves
      # clearing the array every time.
      @discovered = Array(Int64).new(size, 0_i64)
      @clock = 0_i64
      @base = 0_i64
      @leaves = 0

      # One buffer of candidate moves per depth of the search.
      @moves = Array(Array(Int32)).new(size) { Array(Int32).new }
    end

    def run(start : Int32) : Array(Int32)?
      visit(start)
      extend_path(start) ? @path : nil
    end

    private def visit(node : Int32) : Nil
      @visited[node] = true
      @path << node
      @graph[node].each { |other| @free[other] -= 1 }
    end

    private def unvisit(node : Int32) : Nil
      @visited[node] = false
      @path.pop
      @graph[node].each { |other| @free[other] += 1 }
    end

    private def extend_path(current : Int32) : Bool
      return true if @path.size == @graph.size
      return false unless completable?(current)

      # Try the most constrained neighbours first (Warnsdorff's rule).
      moves = @moves[@path.size - 1]
      moves.clear
      @graph[current].each { |other| moves << other unless @visited[other] }
      moves.unstable_sort_by! { |other| {@free[other], other} }

      moves.each do |other|
        visit(other)
        return true if extend_path(other)
        unvisit(other)
      end
      false
    end

    # A necessary condition for the path to be completable from `current`.
    #
    # Split the graph of `current` plus the unvisited regions into biconnected
    # blocks. A path cannot return through a cut vertex, so starting at
    # `current` it can finish only one branch of the block tree. Therefore
    # every unvisited region must be reachable, and the block tree must have at
    # most one leaf away from `current`. This covers dead ends too: two
    # regions with only one way in are two leaves.
    private def completable?(current : Int32) : Bool
      @base = @clock
      @leaves = 0
      explore(current)
      @leaves <= 1 && @clock - @base == @graph.size - @path.size + 1
    end

    # Tarjan's depth-first search. Returns the earliest discovery number
    # reachable from the subtree of `node`.
    private def explore(node : Int32) : Int64
      low = order = @discovered[node] = (@clock += 1)

      @graph[node].each do |other|
        seen = @discovered[other]
        if seen > @base
          low = seen if seen < low
        elsif !@visited[other]
          before = @leaves
          reach = explore(other)
          # `node` cuts off this subtree. It is a leaf block if nothing was
          # cut off further down.
          @leaves += 1 if reach >= order && @leaves == before
          low = reach if reach < low
        end
      end

      low
    end
  end
end
