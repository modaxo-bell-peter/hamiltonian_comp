# Command-line handling, timing and output.
require "option_parser"
require "./finder"

module Hamiltonian
  module CLI
    RUNS         = 10
    DEFAULT_FILE = File.expand_path("../states.json", __DIR__)

    class UsageError < Exception
    end

    record Options,
      threads : Int32 = 1,
      start : String = "wdc",
      regions : Array(String)? = nil,
      file : String = DEFAULT_FILE,
      help : String? = nil

    def self.parse(args : Array(String)) : Options
      threads, start, file = 1, "wdc", DEFAULT_FILE
      regions = nil
      help = nil

      parser = OptionParser.new do |p|
        p.banner = "Usage: run.sh [options]"
        p.on("--threads N", "search threads (default 1)") do |value|
          number = value.to_i?
          raise UsageError.new("--threads needs a positive integer") unless number && number > 0
          threads = number
        end
        p.on("--start CODE", "region to start from (default wdc)") { |value| start = value }
        p.on("--regions A,B,...", "only visit these regions (default all)") do |value|
          regions = value.split(',', remove_empty: true).map(&.strip)
        end
        p.on("--file PATH", "map file (default states.json)") { |value| file = value }
        p.on("-h", "--help", "show this help") { help = p.to_s }
        p.invalid_option { |flag| raise UsageError.new("unknown option #{flag}") }
        p.missing_option { |flag| raise UsageError.new("#{flag} needs a value") }
        p.unknown_args do |rest, _|
          raise UsageError.new("unexpected argument #{rest.first}") unless rest.empty?
        end
      end
      parser.parse(args.dup)

      Options.new(threads, start, regions, file, help)
    end

    def self.median(values : Array(Float64)) : Float64
      sorted = values.sort
      middle = sorted.size // 2
      sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    end

    # Returns the process exit status.
    def self.run(args : Array(String), output : IO = STDOUT, error : IO = STDERR) : Int32
      options = parse(args)
      if help = options.help
        output.puts help
        return 0
      end

      map = Loader.load(options.file)
      if wanted = options.regions
        map = map.restrict(wanted)
      end
      unless map.index?(options.start)
        raise UsageError.new("start region #{options.start} is not among the regions")
      end

      finder = Finder.new(map, options.threads)
      route = nil
      times = Array.new(RUNS) do
        began = Time.instant
        route = finder.find(options.start)
        (Time.instant - began).total_milliseconds
      end

      output.puts route.try(&.join("->")) || "No route exists"
      output.printf("Median time: %.2f ms\n", median(times))
      0
    rescue ex : UsageError | LoadError
      error.puts "error: #{ex.message}"
      2
    end
  end
end
