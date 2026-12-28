require "option_parser"
require "./loader"
require "./finder"

# Command line handling, kept apart from `main.cr` so that it can be tested.
module CLI
  RUNS         = 10
  DEFAULT_DATA = "states.json"

  # Returns the exit status. Finding that there is no route is a success.
  def self.run(args : Array(String), out_io : IO, err_io : IO,
               data : String = DEFAULT_DATA) : Int32
    start = "wdc"
    regions = nil
    help = nil

    OptionParser.parse(args.dup) do |parser|
      parser.banner = "Usage: run.sh [options]"
      parser.on("-s CODE", "--start=CODE", "Start region (default: wdc)") { |v| start = v }
      parser.on("-r CODES", "--regions=CODES", "Comma separated regions to visit (default: all)") do |v|
        regions = v.split(',', remove_empty: true).map(&.strip)
      end
      parser.on("-d FILE", "--data=FILE", "States file (default: states.json)") { |v| data = v }
      parser.on("-h", "--help", "Show this help") { help = parser.to_s }
      parser.unknown_args do |rest, after|
        extra = rest + after
        raise ArgumentError.new("unexpected argument: #{extra.first}") unless extra.empty?
      end
    end

    if text = help
      out_io.puts text
      return 0
    end

    borders = Loader.load(data)
    # A local copy, because Crystal cannot narrow a variable captured by a block.
    chosen = regions
    wanted = chosen || borders.keys

    route = nil
    times = Array.new(RUNS) do
      Time.measure { route = Finder.find(borders, start, wanted) }
    end

    out_io.puts route.try(&.join("->")) || "No route exists"
    out_io.puts "Median time: %.2f ms" % median(times.map(&.total_milliseconds))
    0
  rescue ex : Loader::Error | ArgumentError | OptionParser::Exception
    err_io.puts "error: #{ex.message}"
    1
  end

  def self.median(values : Array(Float64)) : Float64
    sorted = values.sort
    middle = sorted.size // 2
    sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
  end
end
