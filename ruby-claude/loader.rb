# frozen_string_literal: true

require "json"

# Reads and validates the map file.
module Loader
  class Error < StandardError; end

  CODE = /\A[a-z]{2,3}\z/

  module_function

  # Returns a frozen Hash of region code => Array of neighbouring codes.
  def load(path)
    parse(File.read(path, encoding: Encoding::UTF_8))
  rescue SystemCallError => e
    raise Error, "cannot read #{path}: #{e.message}"
  end

  def parse(text)
    raise Error, "file is not valid UTF-8" unless text.valid_encoding?

    data = JSON.parse(text)
    states = data["states"] if data.is_a?(Hash)
    raise Error, 'expected a top-level "states" object' unless states.is_a?(Hash)

    graph = states.to_h { |code, region| [code, borders(code, region)] }
    check_borders(graph)
    graph.freeze
  rescue JSON::ParserError => e
    raise Error, "invalid JSON: #{e.message}"
  end

  def borders(code, region)
    raise Error, "bad region code #{code.inspect}" unless CODE.match?(code)
    raise Error, "#{code}: region must be an object" unless region.is_a?(Hash)
    raise Error, "#{code}: missing name" unless region["name"].is_a?(String)

    list = region["borders"]
    unless list.is_a?(Array) && list.all?(String)
      raise Error, "#{code}: borders must be an array of codes"
    end
    raise Error, "#{code}: duplicate border" if list.uniq.size != list.size

    list.freeze
  end

  def check_borders(graph)
    graph.each do |code, list|
      list.each do |other|
        raise Error, "#{code}: borders itself" if other == code
        raise Error, "#{code}: unknown neighbour #{other.inspect}" unless graph.key?(other)
        raise Error, "#{code} borders #{other}, but not the reverse" unless graph[other].include?(code)
      end
    end
  end

  private_class_method :borders, :check_borders
end
