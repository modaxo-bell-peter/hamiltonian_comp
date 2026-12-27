require "./spec_helper"

private def run(*args)
  output, error = IO::Memory.new, IO::Memory.new
  status = Hamiltonian::CLI.run([*args].map(&.to_s), output, error)
  {status, output.to_s.lines, error.to_s}
end

private TIMING = /\AMedian time: \d+\.\d\d ms\z/

describe Hamiltonian::CLI do
  it "defaults to one thread, starting at wdc" do
    options = Hamiltonian::CLI.parse([] of String)
    options.threads.should eq(1)
    options.start.should eq("wdc")
  end

  it "prints the route and then the median time" do
    status, lines, _ = run("--threads", "1")
    status.should eq(0)
    lines.size.should eq(2)
    assert_route(STATES, "wdc", lines[0].split("->"))
    lines[1].should match(TIMING)
  end

  it "accepts --threads, --start and --regions" do
    status, lines, _ = run("--threads", 4, "--start", "nc", "--regions", "wdc,va,nc")
    status.should eq(0)
    lines[0].should eq("nc->va->wdc")
  end

  it "says when there is no route" do
    status, lines, _ = run("--regions", "wdc,me")
    status.should eq(0)
    lines[0].should eq("No route exists")
    lines[1].should match(TIMING)
  end

  it "reads another map file" do
    file = File.tempfile("map", ".json") do |io|
      io << %({"states":{"x":{"name":"X","borders":["y"]},"y":{"name":"Y","borders":["x"]}}})
    end
    begin
      run("--file", file.path, "--start", "y")[1][0].should eq("y->x")
    ensure
      file.delete
    end
  end

  [
    ["--threads", "0"], ["--threads", "two"], ["--threads"], ["--bogus"], ["extra"],
    ["--start", "zz"], ["--regions", "md,va"], ["--regions", "wdc,zz"], ["--file", "/nope"],
  ].each do |args|
    it "rejects #{args.join(' ')}" do
      output, error = IO::Memory.new, IO::Memory.new
      Hamiltonian::CLI.run(args, output, error).should eq(2)
      error.to_s.should start_with("error: ")
      output.to_s.should be_empty
    end
  end

  it "takes the median" do
    Hamiltonian::CLI.median([3.0, 1.0, 2.0]).should eq(2.0)
    Hamiltonian::CLI.median([4.0, 1.0, 3.0, 2.0]).should eq(2.5)
  end
end
