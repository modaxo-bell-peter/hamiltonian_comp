# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tempfile"

class CliTest < Minitest::Test
  SCRIPT = File.expand_path("../run.sh", __dir__)

  def run_program(*args)
    Dir.chdir("/") { Open3.capture3(SCRIPT, *args) }
  end

  def test_output_format
    [[], ["--threads", "4"]].each do |args|
      out, err, status = run_program(*args)
      assert status.success?, err
      route, timing = out.lines(chomp: true).last(2)
      assert_match(/\Awdc(->[a-z]+){48}\z/, route)
      assert_match(/\AMedian time: \d+\.\d\d ms\z/, timing)
    end
  end

  def test_different_start_regions_and_map
    out, = run_program("--start", "wa", "--regions", "wa,or,id")
    assert_match(/\Awa->or->id$/, out)

    Tempfile.create("map") do |file|
      file.write('{"states":{"a":{"name":"A","borders":[]},"b":{"name":"B","borders":[]}}}')
      file.flush
      out, = run_program("--file", file.path, "--start", "a")
      assert_match(/\ANo route exists\nMedian time: \d+\.\d\d ms\n\z/, out)
    end
  end

  def test_bad_arguments
    [["--threads", "0"], ["--threads", "x"], ["--start", "zz"], ["--bogus"], ["extra"],
     ["--file", "/no/such/file"]].each do |args|
      _, err, status = run_program(*args)
      refute status.success?, args.inspect
      assert_match(/\Aerror: /, err, args.inspect)
    end
  end
end
