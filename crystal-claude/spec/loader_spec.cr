require "./spec_helper"

private def json(states : String) : String
  %({"states": {#{states}}})
end

private def region(code : String, borders = [] of String) : String
  %("#{code}": {"name": "#{code}", "borders": #{borders.to_json}})
end

describe Loader do
  it "reads the supplied map" do
    STATES.size.should eq(49)
    STATES.adjacent?("wdc", "md").should be_true
    STATES.adjacent?("wdc", "me").should be_false
  end

  it "reads a different map" do
    map = Loader.parse(json([region("aa", ["bb"]), region("bb", ["aa"])].join(",")))
    map.codes.should eq(["aa", "bb"])
    map.adjacent?("aa", "bb").should be_true
  end

  {
    "text that is not JSON"    => "nonsense",
    "a non-object document"    => "[]",
    "a missing states object"  => "{}",
    "a non-object entry"       => json(%("a": 1)),
    "a missing name"           => json(%("a": {"borders": []})),
    "missing borders"          => json(%("a": {"name": "A"})),
    "a non-string border"      => json(%("a": {"name": "A", "borders": [1]})),
    "an unknown border"        => json(region("a", ["zz"])),
    "a self border"            => json(region("a", ["a"])),
    "a duplicated border"      => json([region("a", ["b", "b"]), region("b", ["a"])].join(",")),
    "a border that is one-way" => json([region("a", ["b"]), region("b")].join(",")),
  }.each do |description, text|
    it "rejects #{description}" do
      expect_raises(LoadError) { Loader.parse(text) }
    end
  end

  it "reports an unreadable file" do
    expect_raises(LoadError, "cannot read") { Loader.load("/no/such/file.json") }
  end

  it "restricts a map to some of its regions" do
    map = STATES.restrict(["va", "wdc", "md", "wdc"])
    map.codes.sort.should eq(["md", "va", "wdc"])
    map.neighbours.map(&.size).should eq([2, 2, 2])
    expect_raises(LoadError, "unknown region") { STATES.restrict(["zz"]) }
  end
end
