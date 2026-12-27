require "./spec_helper"

private def cli(args = [] of String)
  out_io, err_io = IO::Memory.new, IO::Memory.new
  status = CLI.run(args, MAP, out: out_io, err: err_io)
  {status, out_io.to_s.lines, err_io.to_s}
end

describe CLI do
  it "prints the route and then the median time" do
    status, lines, _ = cli
    status.should eq(0)
    lines.size.should eq(2)
    assert_route(Loader.load(MAP), "wdc", lines[0].split("->"))
    lines[1].should match(/\AMedian time: \d+\.\d\d ms\z/)
  end

  it "accepts a start region and a list of regions" do
    status, lines, _ = cli(["--start", "va", "--regions", "wdc, md,va"])
    status.should eq(0)
    lines[0].should eq("va->wdc->md")
  end

  it "prints that no route exists" do
    status, lines, _ = cli(["-r", "wdc,me"])
    status.should eq(0)
    lines[0].should eq("No route exists")
    lines[1].should start_with("Median time: ")
  end

  it "reads another map file" do
    file = File.tempfile("map", ".json") do |io|
      io << %({"states": {"x": {"name": "X", "borders": ["y"]}, "y": {"name": "Y", "borders": ["x"]}}})
    end
    begin
      cli(["-s", "y", file.path])[1][0].should eq("y->x")
    ensure
      file.delete
    end
  end

  it "fails cleanly on bad input" do
    {
      {["-s", "zz"], 1, "unknown region"},
      {["-r", "md,va"], 1, "unknown region 'wdc'"},
      {["/nonexistent.json"], 1, "cannot read"},
      {["--bogus"], 2, "--bogus"},
      {["--start"], 2, "--start"},
      {["a.json", "b.json"], 2, "more than one"},
    }.each do |(args, expected, message)|
      out_io, err_io = IO::Memory.new, IO::Memory.new
      CLI.run(args, MAP, out: out_io, err: err_io).should eq(expected)
      out_io.to_s.should be_empty
      err_io.to_s.should contain(message)
    end
  end

  it "takes the median of an even number of values" do
    CLI.median([4.0, 1.0, 3.0, 2.0]).should eq(2.5)
  end

  it "builds and runs through run.sh from another directory" do
    output = IO::Memory.new
    status = Process.run(File.join(ROOT, "run.sh"), ["-s", "me"], chdir: Dir.tempdir, output: output)
    status.success?.should be_true
    output.to_s.lines.last.should start_with("Median time: ")
  end
end
