require "./spec_helper"

private def run(args = [] of String)
  out_io = IO::Memory.new
  err_io = IO::Memory.new
  status = CLI.run(args, out_io, err_io, DATA_FILE)
  {status, out_io.to_s.lines, err_io.to_s}
end

describe CLI do
  it "prints the route, then the median time last" do
    status, lines, _ = run
    status.should eq 0
    lines.size.should eq 2
    assert_route(lines[0].split("->"), Loader.load(DATA_FILE), "wdc")
    lines[1].should match(/\AMedian time: \d+\.\d\d ms\z/)
  end

  it "accepts a start and a list of regions" do
    status, lines, _ = run(["--start", "me", "--regions=me,nh,vt"])
    status.should eq 0
    lines[0].should eq "me->nh->vt"
  end

  it "says when no route exists" do
    status, lines, _ = run(["-s", "ny"])
    status.should eq 0
    lines[0].should eq "No route exists"
    lines[1].should start_with "Median time: "
  end

  it "reports bad input on standard error" do
    [["-s", "zz"], ["--nope"], ["stray"], ["-s"], ["-d", "missing.json"]].each do |args|
      status, lines, error = run(args)
      status.should eq 1
      lines.should be_empty
      error.should start_with "error: "
    end
  end

  it "takes the median of an even or odd number of values" do
    CLI.median([4.0, 1.0, 3.0, 2.0]).should eq 2.5
    CLI.median([3.0, 1.0, 2.0]).should eq 2.0
  end
end
