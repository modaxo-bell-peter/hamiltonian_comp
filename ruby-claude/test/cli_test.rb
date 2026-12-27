# frozen_string_literal: true

require_relative "helper"
require_relative "../main"
require "open3"
require "stringio"
require "tempfile"

class CliTest < Minitest::Test
  RUN = File.expand_path("../run.sh", __dir__)
  TIME = /\AMedian time: \d+\.\d\d ms\n\z/

  def cli(*args)
    out = StringIO.new
    err = StringIO.new
    status = CLI.run(args, out: out, err: err)
    [status, out.string.lines, err.string]
  end

  def test_run_script_from_another_directory
    out, status = Open3.capture2(RUN, chdir: "/")
    assert status.success?
    route, time = out.lines
    graph = Loader.load(DATA_FILE)
    assert_route graph, graph.keys, "wdc", route.chomp.split("->")
    assert_match TIME, time
  end

  def test_start_and_regions_options
    status, lines, = cli("--start", "va", "--regions", "wdc,md,va")
    assert_equal 0, status
    assert_equal "va->wdc->md\n", lines.first
    assert_match TIME, lines.last
  end

  def test_reports_no_route
    status, lines, = cli("--regions", "wdc,ca")
    assert_equal 0, status
    assert_equal "No route exists\n", lines.first
    assert_match TIME, lines.last
  end

  def test_reads_the_map_from_the_given_file
    Tempfile.create("map") do |file|
      file.write('{"states": {"aa": {"name": "A", "borders": ["bb"]}, "bb": {"name": "B", "borders": ["aa"]}}}')
      file.close
      _, lines, = cli("--data", file.path, "--start", "bb")
      assert_equal "bb->aa\n", lines.first
    end
  end

  def test_bad_input_fails_with_a_message
    [%w[--start zz], %w[--regions wdc,zz], %w[--data nowhere], %w[--bogus], %w[stray]].each do |args|
      status, lines, err = cli(*args)
      assert_equal 2, status, args.inspect
      assert_empty lines
      assert_match(/\Aerror: /, err)
    end
  end

  def test_median
    assert_equal 2.5, CLI.median([4, 1, 3, 2])
  end
end
