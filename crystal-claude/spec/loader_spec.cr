require "./spec_helper"

private def document(states : String) : String
  %({"states": #{states}})
end

private def rejects(json : String, message : String, file = __FILE__, line = __LINE__)
  expect_raises(Loader::Error, message, file: file, line: line) { Loader.parse(json) }
end

describe Loader do
  it "reads the supplied data" do
    borders = Loader.load(DATA_FILE)
    borders.size.should eq 49
    borders["wdc"].sort.should eq %w[md va]
  end

  it "rejects a missing file" do
    expect_raises(Loader::Error, "cannot read") { Loader.load("no-such-file.json") }
  end

  it "rejects malformed data" do
    rejects "not json", "invalid data"
    rejects "{}", "invalid data"
    rejects document(%([])), "invalid data"
    rejects document(%({"a": {"name": "A"}})), "invalid data"
    rejects document(%({"a": {"name": "A", "borders": [1]}})), "invalid data"
    rejects document("{}"), "no regions"
  end

  it "rejects inconsistent borders" do
    rejects document(%({"a": {"name": "A", "borders": ["b"]}})), "unknown region b"
    rejects document(%({"a": {"name": "A", "borders": ["a"]}})), "borders itself"
    rejects document(%({"a": {"name": "A", "borders": ["b", "b"]},
                        "b": {"name": "B", "borders": ["a"]}})), "more than once"
    rejects document(%({"a": {"name": "A", "borders": ["b"]},
                        "b": {"name": "B", "borders": []}})), "not the reverse"
  end
end
