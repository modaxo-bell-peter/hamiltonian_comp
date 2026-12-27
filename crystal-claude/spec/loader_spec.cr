require "./spec_helper"

private def rejects(json : String, message : String | Regex)
  expect_raises(Loader::Error, message) { Loader.parse(json) }
end

describe Loader do
  it "reads the supplied map" do
    map = Loader.load(MAP)
    map.size.should eq(49)
    map.neighbours[map.index("wdc")].map { |i| map.codes[i] }.sort.should eq(["md", "va"])
  end

  it "reports a missing file" do
    expect_raises(Loader::Error, "cannot read") { Loader.load("/nonexistent.json") }
  end

  it "rejects malformed data" do
    rejects "not json", "invalid map data"
    rejects "{}", "invalid map data"
    rejects %({"states": []}), "invalid map data"
    rejects %({"states": {"a": {"name": "A"}}}), "invalid map data"
    rejects %({"states": {"a": {"borders": []}}}), "invalid map data"
    rejects %({"states": {"a": {"name": "A", "borders": [1]}}}), "invalid map data"
    rejects %({"states": {}}), "no regions"
  end

  it "rejects inconsistent borders" do
    rejects %({"states": {"a": {"name": "A", "borders": ["b"]}}}), "unknown region 'b'"
    rejects %({"states": {"a": {"name": "A", "borders": ["a"]}}}), "borders itself"
    rejects %({"states": {"a": {"name": "A", "borders": ["b"]},
                          "b": {"name": "B", "borders": []}}}), "not mutual"
    rejects %({"states": {"a": {"name": "A", "borders": ["b", "b"]},
                          "b": {"name": "B", "borders": ["a"]}}}), "twice"
  end

  it "restricts the map to a list of regions" do
    small = graph("a-b", "b-c", "c-a").restrict(["c", "a"])
    small.codes.should eq(["c", "a"])
    small.neighbours.should eq([[1], [0]])
  end

  it "rejects a bad list of regions" do
    expect_raises(Loader::Error, "unknown region") { graph("a-b").restrict(["a", "z"]) }
    expect_raises(Loader::Error, "twice") { graph("a-b").restrict(["a", "a"]) }
  end
end
