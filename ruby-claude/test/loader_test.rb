# frozen_string_literal: true

require_relative "helper"

class LoaderTest < Minitest::Test
  def document(borders)
    JSON.generate(states: borders.to_h { |code, list| [code, { name: code.upcase, borders: list }] })
  end

  def test_loads_the_supplied_map
    graph = Loader.load(DATA_FILE)
    assert_equal 49, graph.size
    assert_equal %w[md va], graph["wdc"].sort
  end

  def test_parses_a_valid_document
    assert_equal({ "aa" => ["bb"], "bb" => ["aa"] }, Loader.parse(document("aa" => ["bb"], "bb" => ["aa"])))
  end

  def test_rejects_invalid_documents
    [
      "not json", "[]", "{}", '{"states": []}',
      '{"states": {"aa": 1}}',
      '{"states": {"aa": {"borders": []}}}',
      '{"states": {"aa": {"name": "A"}}}',
      '{"states": {"aa": {"name": "A", "borders": [1]}}}',
      document("toolong" => []),
      document("aa" => ["aa"]),
      document("aa" => ["zz"]),
      document("aa" => ["bb"], "bb" => []),
      document("aa" => %w[bb bb], "bb" => ["aa"])
    ].each do |text|
      assert_raises(Loader::Error, text) { Loader.parse(text) }
    end
  end

  def test_reports_a_missing_file
    assert_raises(Loader::Error) { Loader.load("no/such/file.json") }
  end
end
