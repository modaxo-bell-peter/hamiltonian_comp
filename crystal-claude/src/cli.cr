require "option_parser"
require "./loader"
require "./finder"

# The command line: options, output and timing.
module CLI
  DEFAULT_START = "wdc"
  RUNS          = 10

  # Returns the exit status: 0 for an answer (including "no route"), 1 for bad
  # map data or an unknown region, 2 for bad usage.
  def self.run(args : Array(String), default_file : String, out output : IO, err : IO) : Int32
    start = DEFAULT_START
    regions = nil.as(Array(String)?)
    files = [] of String
    help = nil.as(String?)

    OptionParser.parse(args.dup) do |parser|
      parser.banner = "Usage: run.sh [options] [map.json]"
      parser.on("-s CODE", "--start=CODE", "region to start from (default: #{DEFAULT_START})") { |code| start = code }
      parser.on("-r CODES", "--regions=CODES", "comma-separated regions to visit (default: all)") do |list|
        regions = list.split(',').map(&.strip).reject(&.empty?)
      end
      parser.on("-h", "--help", "show this help") { help = parser.to_s }
      parser.unknown_args { |before, after| files = before + after }
    end

    if text = help
      output.puts text
      return 0
    end
    if files.size > 1
      err.puts "error: more than one map file given"
      return 2
    end

    graph = Loader.load(files.first? || default_file)
    if wanted = regions
      graph = graph.restrict(wanted)
    end
    report(graph, start, output)
    0
  rescue ex : OptionParser::Exception
    err.puts "error: #{ex.message}"
    2
  rescue ex : Loader::Error
    err.puts "error: #{ex.message}"
    1
  end

  private def self.report(graph : Loader::Graph, start : String, output : IO) : Nil
    route = nil.as(Array(String)?)
    times = Array(Float64).new(RUNS) do
      began = Time.instant
      route = Finder.find(graph, start)
      began.elapsed.total_milliseconds
    end

    if found = route
      output.puts found.join("->")
    else
      output.puts "No route exists"
    end
    output.printf("Median time: %.2f ms\n", median(times))
  end

  def self.median(values : Array(Float64)) : Float64
    sorted = values.sort
    middle = sorted.size // 2
    sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
  end
end
