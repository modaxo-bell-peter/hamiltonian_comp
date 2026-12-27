# frozen_string_literal: true

require "etc"
require "set"

# Finds a Hamiltonian path from a given start region.
#
# Regions are numbered and sets of regions are Integer bit masks, which stay
# allocation-free immediates for maps of up to 62 regions (and keep working, as
# bignums, beyond that).
class RouteFinder
  # Limit on remembered dead states, to bound memory on very hard maps.
  MEMO_LIMIT = 2_000_000
  # Subproblems handed out per worker, so that idle workers find more to do.
  TASKS_PER_WORKER = 16

  def self.parallel? = Process.respond_to?(:fork)

  # graph   - Hash of code => neighbouring codes (borders must be mutual)
  # start   - code the route begins at
  # regions - codes to visit; borders leading outside them are ignored
  def initialize(graph, start:, regions: graph.keys)
    @codes = regions.uniq
    unknown = @codes.reject { |code| graph.key?(code) }
    raise ArgumentError, "unknown region(s): #{unknown.join(', ')}" unless unknown.empty?

    index = @codes.each_with_index.to_h
    @start = index.fetch(start) do
      raise ArgumentError, "start region #{start.inspect} is not among the regions to visit"
    end
    @neighbours = @codes.map { |code| graph[code].filter_map { |other| index[other] }.freeze }
    @masks = @neighbours.map { |list| list.reduce(0) { |mask, i| mask | (1 << i) } }
    @size = @codes.size
  end

  # Returns the route as an Array of codes, or nil if there is none.
  def find(threads: 1)
    raise ArgumentError, "threads must be at least 1" if threads < 1

    workers = [threads, Etc.nprocessors].min
    remaining = ((1 << @size) - 1) & ~(1 << @start)
    path = if workers > 1 && self.class.parallel?
             search_parallel(remaining, workers)
           else
             search([@start], remaining)
           end
    path&.map { |i| @codes[i] }
  end

  private

  # Depth-first search extending +path+; returns a complete path or nil.
  def search(path, remaining)
    reset_scratch
    extend_path(path.dup, remaining)
  end

  def reset_scratch
    @dead = Set.new
    @seen = Array.new(@size, 0)
    @order = Array.new(@size, 0)
    @low = Array.new(@size, 0)
    @stamp = 0
  end

  def extend_path(path, remaining)
    return path if remaining.zero?

    current = path.last
    key = remaining * @size + current
    return if @dead.include?(key)

    if feasible?(current, remaining)
      moves(current, remaining).each do |move|
        path.push(move)
        return path if extend_path(path, remaining & ~(1 << move))

        path.pop
      end
    end
    @dead.add(key) if @dead.size < MEMO_LIMIT
    nil
  end

  # Candidate next regions, most constrained first (Warnsdorff's rule).
  def moves(current, remaining)
    candidates = @neighbours[current].select { |i| remaining[i] == 1 }
    candidates.sort_by! { |i| degree(i, remaining) * @size + i }
  end

  def degree(region, set) = size_of(@masks[region] & set)

  def size_of(set)
    count = 0
    until set.zero?
      set &= set - 1
      count += 1
    end
    count
  end

  # Necessary conditions for a path from +current+ through all of +remaining+,
  # checked with one depth-first walk (Tarjan's cut vertex algorithm):
  #   * every remaining region is reachable;
  #   * at most one region is a dead end, as only the last one can be;
  #   * removing +current+ leaves one piece, and removing any other region
  #     leaves at most two, since a path cannot return to visit a third.
  def feasible?(current, remaining)
    @allowed = remaining | (1 << current)
    @root = current
    @stamp += 1
    @visited = 0
    @dead_ends = 0
    walk(current, -1) && @visited == size_of(@allowed)
  end

  def walk(node, parent)
    @seen[node] = @stamp
    @order[node] = @low[node] = (@visited += 1)
    degree = 0
    cut_off = 0
    @neighbours[node].each do |other|
      next if @allowed[other].zero?

      degree += 1
      if @seen[other] != @stamp
        return false unless walk(other, node)

        @low[node] = @low[other] if @low[other] < @low[node]
        cut_off += 1 if @low[other] >= @order[node]
      elsif other != parent && @order[other] < @low[node]
        @low[node] = @order[other]
      end
    end
    # A region other than the start with a single way in must come last.
    return false if degree == 1 && node != @root && (@dead_ends += 1) > 1

    # For the start, every cut off child is a separate piece; for any other
    # region there is also the piece holding the start.
    cut_off <= 1
  end

  # Splits the search tree into many prefixes and shares them among forked
  # processes (real parallelism, unaffected by the global VM lock). The first
  # route found wins.
  def search_parallel(remaining, count)
    reset_scratch
    tasks = [[[@start], remaining]]
    while tasks.size < count * TASKS_PER_WORKER
      tasks = tasks.flat_map do |path, rest|
        return path if rest.zero?
        next [] unless feasible?(path.last, rest)

        moves(path.last, rest).map { |move| [path + [move], rest & ~(1 << move)] }
      end
      return if tasks.empty?
    end
    run_workers(tasks, [count, tasks.size].min)
  end

  def run_workers(tasks, count)
    workers = {}
    count.times { spawn_worker(tasks, workers) }
    pending = (0...tasks.size).to_a
    workers.each_value { |worker| assign(worker, pending.shift) }
    busy = workers.size

    while busy.positive?
      ready, = IO.select(workers.keys)
      ready.each do |reader|
        path = receive(reader)
        return path if path

        task = pending.shift
        task ? assign(workers[reader], task) : (busy -= 1)
      end
    end
    nil
  ensure
    stop_workers(workers)
  end

  def spawn_worker(tasks, workers)
    task_reader, task_writer = IO.pipe
    result_reader, result_writer = IO.pipe
    pid = fork do
      # Drop the parent's ends, including those inherited for earlier workers.
      workers.each { |reader, worker| [reader, worker[:writer]].each(&:close) }
      task_writer.close
      result_reader.close
      work(tasks, task_reader, result_writer)
    end
    task_reader.close
    result_writer.close
    workers[result_reader] = { pid: pid, writer: task_writer }
  end

  def work(tasks, input, output)
    reset_scratch
    while (line = input.gets)
      path, remaining = tasks[Integer(line)]
      # Dead states stay dead whichever prefix led there, so keep the memo.
      result = Marshal.dump(extend_path(path.dup, remaining))
      output.write([result.bytesize].pack("N"), result)
      output.flush
    end
  ensure
    exit!(0)
  end

  def assign(worker, task)
    worker[:writer].puts(task)
  end

  def receive(reader)
    header = reader.read(4) or raise "a search worker exited unexpectedly"
    Marshal.load(reader.read(header.unpack1("N")))
  end

  def stop_workers(workers)
    workers.each do |reader, worker|
      Process.kill(:KILL, worker[:pid])
      Process.wait(worker[:pid])
      reader.close
      worker[:writer].close
    end
  end
end
