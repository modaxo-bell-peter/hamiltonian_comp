# frozen_string_literal: true

require "optparse"
require_relative "loader"
require_relative "route_finder"

# Command line front end.
module Main
  RUNS = 10

  module_function

  def run(argv, out: $stdout, err: $stderr)
    options = parse_options(argv)
    return out.puts(options[:help]) || 0 if options[:help]

    graph = Loader.load(options[:file])
    finder = RouteFinder.new(graph, start: options[:start], regions: options[:regions] || graph.keys)

    if options[:threads] > 1 && !RouteFinder.parallel?
      out.puts "This Ruby cannot run work in parallel; searching on a single thread."
    end
    route, median = measure(finder, options[:threads])
    out.puts(route ? route.join("->") : "No route exists")
    out.puts format("Median time: %.2f ms", median)
    0
  rescue OptionParser::ParseError, Loader::Error, ArgumentError => e
    err.puts "error: #{e.message}"
    1
  end

  def parse_options(argv)
    options = { threads: 1, start: "wdc", file: File.join(__dir__, "states.json") }
    parser = OptionParser.new do |opts|
      opts.banner = "Usage: run.sh [options]"
      opts.on("--threads N", /\A\d+\z/, "cores to use (default 1)") { |n| options[:threads] = Integer(n, 10) }
      opts.on("--start CODE", "region to start from (default wdc)") { |code| options[:start] = code }
      opts.on("--regions A,B,C", Array, "visit only these regions") { |list| options[:regions] = list }
      opts.on("--file PATH", "map to read (default states.json)") { |path| options[:file] = path }
      opts.on("-h", "--help", "show this help") { options[:help] = opts.help }
    end
    rest = parser.parse(argv)
    raise OptionParser::NeedlessArgument, rest.join(" ") unless rest.empty?

    options
  end

  # Times the route finder alone; returns the route and the median in ms.
  def measure(finder, threads)
    route = nil
    times = Array.new(RUNS) do
      began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      route = finder.find(threads: threads)
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - began) * 1000.0
    end.sort
    [route, (times[(RUNS - 1) / 2] + times[RUNS / 2]) / 2]
  end
end

if $PROGRAM_NAME == __FILE__
  RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
  exit Main.run(ARGV)
end
