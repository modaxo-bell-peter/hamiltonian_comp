require "./loader"
require "./wide_set"

# Finds a Hamiltonian path: a route from a start region that visits every region
# of the graph exactly once.
#
# The search is a depth-first backtracking over bit sets with three refinements:
#
# * a partial route is abandoned as soon as the unvisited regions can no longer
#   be threaded in one pass (see `Search#chain?`);
# * the neighbour with the fewest onward moves is tried first;
# * positions (current region, unvisited set) known to fail are remembered.
module Finder
  # Returns the route as region codes, or nil if there is none.
  def self.find(graph : Loader::Graph, start : String) : Array(String)?
    from = graph.index(start)

    # Generics are specialised at compile time, so maps that fit in a machine
    # integer pay nothing for the support of larger ones.
    route =
      if graph.size <= 64
        Search(UInt64).new(graph).route(from)
      elsif graph.size <= 128
        Search(UInt128).new(graph).route(from)
      else
        Search(WideSet).new(graph).route(from)
      end

    route.try &.map { |i| graph.codes[i] }
  end

  # `S` is a set of region numbers: an unsigned integer or a `WideSet`.
  private class Search(S)
    # Bounds the memory used by the record of failed positions.
    MEMO_LIMIT = 1_000_000

    @empty : S
    @single : Array(S)
    @adjacent : Array(S)

    def initialize(graph : Loader::Graph)
      size = graph.size
      @empty = Bits.empty(S, size).as(S)
      @single = Array(S).new(size) { |i| Bits.single(S, size, i) }
      @adjacent = graph.neighbours.map { |list| list.reduce(@empty) { |set, i| set | @single[i] } }
      @found = Array(Int32).new(size)
      @failed = Set({S, Int32}).new
      # Scratch space for `chain?`.
      @order = Array(Int32).new(size, 0)
      @low = Array(Int32).new(size, 0)
      @counter = 0
    end

    def route(start : Int32) : Array(Int32)?
      unvisited = @single.reduce(@empty) { |set, one| set | one } ^ @single[start]
      @found << start
      extend_from(start, unvisited) ? @found : nil
    end

    private def extend_from(here : Int32, unvisited : S) : Bool
      return true if unvisited == @empty

      key = {unvisited, here}
      return false if @failed.includes?(key)

      if chain?(here, unvisited)
        moves = [] of {Int32, Int32}
        Bits.each(@adjacent[here] & unvisited) do |to|
          moves << {Bits.count(@adjacent[to] & unvisited), to}
        end
        moves.unstable_sort!

        moves.each do |(_, to)|
          @found << to
          return true if extend_from(to, unvisited ^ @single[to])
          @found.pop
        end
      end

      @failed << key if @failed.size < MEMO_LIMIT
      false
    end

    # A necessary condition for a route from `here` through all of `unvisited`:
    # those regions are all reachable, and their biconnected blocks form a
    # single chain with `here` at one end. A route cannot return through a cut
    # vertex, so any branching in the tree of blocks strands some region.
    private def chain?(here : Int32, unvisited : S) : Bool
      @order.fill(0)
      @counter = 0
      scope = unvisited | @single[here]
      return false if visit(here, scope) < 0
      @counter == Bits.count(scope)
    end

    # Tarjan's articulation point search. Returns the number of blocks hanging
    # below the still-open block of `v`, or -1 once the blocks cannot be a chain.
    private def visit(v : Int32, scope : S) : Int32
      @counter += 1
      @order[v] = @low[v] = @counter
      closed = 0 # blocks that hang from v itself
      open = 0   # blocks that hang from other members of v's open block

      Bits.each(@adjacent[v] & scope) do |w|
        if @order[w] == 0
          below = visit(w, scope)
          return -1 if below < 0

          if @low[w] >= @order[v]
            closed += 1
          else
            open += below
            @low[v] = Math.min(@low[v], @low[w])
          end
        else
          @low[v] = Math.min(@low[v], @order[w])
        end
      end

      closed + open > 1 ? -1 : closed + open
    end
  end
end
