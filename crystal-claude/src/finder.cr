# Finds a Hamiltonian path from a given start region.
#
# The method is a depth-first search that:
# * tries the neighbour with the fewest onward moves first (Warnsdorff's rule);
# * abandons a partial route as soon as the unvisited regions provably cannot be
#   walked in one pass (see `Worker#feasible?`);
# * remembers dead (visited set, current region) states.
# It is exhaustive, so failure to find a route proves that none exists.
#
# Parallel search needs Crystal's execution contexts. A build with
# `-Dwithout_mt` leaves them out and is strictly single-threaded.
{% unless flag?(:without_mt) %}
  require "wait_group"
{% end %}
require "./loader"
require "./bitset"

module Hamiltonian
  # A partial route: the regions so far and those still to be visited.
  record Prefix(S), path : Array(Int32), unvisited : S

  class Finder
    PREFIXES_PER_THREAD = 32

    getter threads : Int32
    {% unless flag?(:without_mt) %}
      @context : Fiber::ExecutionContext::Parallel?
    {% end %}

    # With more than one thread, the context is created here, once, so that
    # repeated searches reuse its system threads.
    def initialize(@map : RegionMap, threads : Int32 = 1)
      raise ArgumentError.new("threads must be at least 1") if threads < 1
      cores = {% if flag?(:without_mt) %} 1 {% else %} Math.max(System.cpu_count.to_i32, 1) {% end %}
      @threads = Math.min(threads, cores)
      {% unless flag?(:without_mt) %}
        @context = @threads > 1 ? Fiber::ExecutionContext::Parallel.new("search", @threads) : nil
      {% end %}
    end

    # Returns the route as region codes, or nil if there is none.
    def find(start : String) : Array(String)?
      from = @map.index(start)
      path =
        if @map.size <= 64
          search(0_u64, from)
        elsif @map.size <= 128
          search(0_u128, from)
        else
          search(WideSet.empty(@map.size), from)
        end
      path.try &.map { |i| @map.codes[i] }
    end

    private def search(empty : S, start : Int32) : Array(Int32)? forall S
      adjacency = @map.neighbours.map do |list|
        list.reduce(empty) { |set, i| Bits.with(set, i) }
      end
      unvisited = empty
      @map.size.times { |i| unvisited = Bits.with(unvisited, i) unless i == start }
      root = Prefix(S).new([start], unvisited)

      stop = Atomic(Bool).new(false)
      worker = Worker(S).new(adjacency, pointerof(stop))
      return root.path if Bits.empty?(unvisited)
      return unless worker.feasible?(start, unvisited)

      {% unless flag?(:without_mt) %}
        if context = @context
          return search_parallel(context, adjacency, worker, root)
        end
      {% end %}
      worker.run(root)
    end

    {% unless flag?(:without_mt) %}
      # Splits the top of the search tree into many subtrees, which the threads
      # take from a shared queue until one finds a route or all are exhausted.
      private def search_parallel(context, adjacency : Array(S), splitter : Worker(S), root : Prefix(S)) : Array(Int32)? forall S
        frontier = [root]
        while frontier.size < threads * PREFIXES_PER_THREAD
          deeper = [] of Prefix(S)
          frontier.each do |prefix|
            splitter.expand(prefix) do |child|
              return child.path if Bits.empty?(child.unvisited)
              deeper << child
            end
          end
          return if deeper.empty?
          frontier = deeper
        end

        stop = Atomic(Bool).new(false)
        flag = pointerof(stop)
        cursor = Atomic(Int32).new(0)
        results = Channel(Array(Int32)).new(threads)
        group = WaitGroup.new(threads)

        threads.times do
          context.spawn do
            worker = Worker(S).new(adjacency, flag)
            until stop.get(:relaxed)
              i = cursor.add(1)
              break if i >= frontier.size
              if path = worker.run(frontier[i])
                stop.set(true)
                results.send(path)
              end
            end
          ensure
            group.done
          end
        end

        group.wait
        results.close
        results.receive?
      end
    {% end %}
  end

  # The state belonging to one thread of the search.
  class Worker(S)
    MEMO_LIMIT = 1 << 20

    @path = [] of Int32
    @empty : S

    def initialize(@adjacency : Array(S), @stop : Pointer(Atomic(Bool)))
      n = @adjacency.size
      @empty = @adjacency[0] ^ @adjacency[0]
      @dead = Set({S, Int32}).new
      # One list of candidate moves per depth, reused to avoid allocation.
      @moves = Array(Array({Int32, Int32})).new(n) { [] of {Int32, Int32} }
      # Scratch space for the depth-first numbering in `feasible?`.
      @order = Array(Int32).new(n, 0)
      @low = Array(Int32).new(n, 0)
      @seen = @empty
      @open = @empty
      @cuts = @empty
      @clock = 0
    end

    # Searches below `prefix`, returning a complete route if there is one.
    def run(prefix : Prefix(S)) : Array(Int32)?
      @path.clear
      @path.concat(prefix.path)
      descend(prefix.path.last, prefix.unvisited) ? @path.dup : nil
    end

    # Yields each viable one-step extension of `prefix`, most promising first.
    def expand(prefix : Prefix(S), & : Prefix(S) ->)
      moves(prefix.path.last, prefix.unvisited, prefix.path.size - 1).each do |(_, nxt)|
        rest = prefix.unvisited ^ Bits.with(@empty, nxt)
        next unless Bits.empty?(rest) || feasible?(nxt, rest)
        yield Prefix(S).new(prefix.path + [nxt], rest)
      end
    end

    private def descend(head : Int32, unvisited : S) : Bool
      return true if Bits.empty?(unvisited)
      return false if @stop.value.get(:relaxed)
      key = {unvisited, head}
      return false if @dead.includes?(key)

      moves(head, unvisited, @path.size - 1).each do |(_, nxt)|
        rest = unvisited ^ Bits.with(@empty, nxt)
        next unless Bits.empty?(rest) || feasible?(nxt, rest)
        @path << nxt
        return true if descend(nxt, rest)
        @path.pop
      end

      @dead << key if @dead.size < MEMO_LIMIT
      false
    end

    # The unvisited neighbours of `head` as {onward moves, region}, sorted.
    # The list is valid until the next call made at the same depth.
    private def moves(head : Int32, unvisited : S, depth : Int32) : Array({Int32, Int32})
      found = @moves[depth]
      found.clear
      Bits.each(@adjacency[head] & unvisited) do |i|
        found << {(@adjacency[i] & unvisited).popcount.to_i32, i}
      end
      found.sort!
      found
    end

    # Necessary conditions for a path that starts at `head` and covers all of
    # `unvisited`, checked with one pass of Tarjan's block (biconnected
    # component) algorithm. The regions must be connected, and their blocks must
    # form a single chain with `head` at one end: no region joins more than two
    # blocks (`head` only one), and no block is entered from more than two sides.
    def feasible?(head : Int32, unvisited : S) : Bool
      allowed = Bits.with(unvisited, head)
      @seen = @open = @cuts = @empty
      @clock = 0
      visit(head, allowed) && @seen == allowed
    end

    private def visit(v : Int32, allowed : S) : Bool
      @seen = Bits.with(@seen, v)
      @open = Bits.with(@open, v)
      @order[v] = @low[v] = (@clock += 1)

      # The root (order 1) starts as if it had no block above it, like any
      # other region, except that it may belong to only one block in total.
      Bits.each(@adjacency[v] & allowed) do |w|
        if Bits.includes?(@seen, w)
          @low[v] = Math.min(@low[v], @order[w])
          next
        end

        before = @open
        return false unless visit(w, allowed)
        @low[v] = Math.min(@low[v], @low[w])
        next if @low[w] < @order[v]

        # `v` separates the block just completed from the rest of the map.
        return false if Bits.includes?(@cuts, v)
        @cuts = Bits.with(@cuts, v)
        members = @open ^ before
        return false if (members & @cuts).popcount > 1
        @open = before
      end
      true
    end
  end
end
