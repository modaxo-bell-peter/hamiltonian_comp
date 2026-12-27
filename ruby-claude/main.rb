# frozen_string_literal: true

require "optparse"
require_relative "loader"
require_relative "finder"

# Command line front end.
module CLI
  RUNS = 10

  module_function

  # Returns the process exit status.
  def run(argv, out: $stdout, err: $stderr)
    options = { start: "wdc", data: File.join(__dir__, "states.json"), regions: nil }
    parser = option_parser(options)
    rest = parser.parse(argv)
    raise OptionParser::NeedlessArgument, rest.join(" ") unless rest.empty?
    return out.puts(parser.help) || 0 if options[:help]

    graph = Loader.load(options[:data])
    finder = Finder.new(graph, options[:regions] || graph.keys)
    route, median = measure(finder, options[:start])
    out.puts(route ? route.join("->") : "No route exists")
    out.puts(format("Median time: %.2f ms", median))
    0
  rescue OptionParser::ParseError, Loader::Error, ArgumentError => e
    err.puts("error: #{e.message}")
    2
  end

  # Times the route finder alone; returns [route, median milliseconds].
  def measure(finder, start)
    route = nil
    times = Array.new(RUNS) do
      before = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      route = finder.route(start)
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - before) * 1000
    end
    [route, median(times)]
  end

  def median(values)
    sorted = values.sort
    (sorted[(sorted.size - 1) / 2] + sorted[sorted.size / 2]) / 2.0
  end

  def option_parser(options)
    OptionParser.new do |o|
      o.banner = "Usage: run.sh [options]"
      o.on("--start CODE", "region to start from (default wdc)") { options[:start] = it }
      o.on("--regions CODES", Array, "comma-separated regions to visit (default all)") { options[:regions] = it }
      o.on("--data FILE", "map file (default states.json)") { options[:data] = it }
      o.on("-h", "--help", "show this help") { options[:help] = true }
    end
  end
end

exit CLI.run(ARGV) if $PROGRAM_NAME == __FILE__
