# frozen_string_literal: true

require "minitest/autorun"
require "tempfile"
require_relative "../loader"

class LoaderTest < Minitest::Test
  def map(borders)
    JSON.generate("states" => borders.to_h { |code, list| [code, { "name" => code.upcase, "borders" => list }] })
  end

  def assert_rejected(text, message)
    error = assert_raises(Loader::Error) { Loader.parse(text) }
    assert_match message, error.message
  end

  def test_loads_the_supplied_data
    graph = Loader.load(File.join(__dir__, "..", "states.json"))
    assert_equal 49, graph.size
    assert_equal %w[md va], graph["wdc"].sort
  end

  def test_reads_whatever_file_it_is_given
    Tempfile.create("map") do |file|
      file.write(map("a" => ["b"], "b" => ["a"]))
      file.flush
      assert_equal({ "a" => ["b"], "b" => ["a"] }, Loader.load(file.path))
    end
  end

  def test_missing_file
    assert_raises(Loader::Error) { Loader.load("/no/such/file.json") }
  end

  def test_rejects_bad_documents
    assert_rejected "{", /invalid JSON/
    assert_rejected "[]", /states/
    assert_rejected '{"states": []}', /states/
    assert_rejected '{"states": {"a": 1}}', /object/
    assert_rejected '{"states": {"a": {"borders": []}}}', /name/
    assert_rejected '{"states": {"a": {"name": "A"}}}', /border codes/
    assert_rejected '{"states": {"a": {"name": "A", "borders": [1]}}}', /border codes/
  end

  def test_rejects_inconsistent_borders
    assert_rejected map("a" => ["a"]), /itself/
    assert_rejected map("a" => ["z"]), /unknown/
    assert_rejected map("a" => ["b"], "b" => []), /not mutual/
    assert_rejected map("a" => %w[b b], "b" => ["a"]), /twice/
  end
end
