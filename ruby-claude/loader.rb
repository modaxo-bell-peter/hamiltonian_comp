# frozen_string_literal: true

require "json"

# Reads and validates a map of regions from a states.json file.
module Loader
  class Error < StandardError; end

  module_function

  # Returns a frozen Hash of region code => Array of neighbouring codes.
  def load(path)
    parse(File.read(path, encoding: "UTF-8"))
  rescue SystemCallError => e
    raise Error, "cannot read #{path}: #{e.message}"
  end

  def parse(text)
    raise Error, "the file is not valid UTF-8" unless text.valid_encoding?

    document = JSON.parse(text)
    states = document["states"] if document.is_a?(Hash)
    raise Error, 'expected a top-level "states" object' unless states.is_a?(Hash)

    graph = states.to_h { |code, region| [code, borders_of(code, region)] }
    check_borders(graph)
    graph.freeze
  rescue JSON::ParserError => e
    raise Error, "invalid JSON: #{e.message}"
  end

  def borders_of(code, region)
    raise Error, "region #{code.inspect} must be an object" unless region.is_a?(Hash)
    raise Error, "region #{code.inspect} needs a string name" unless region["name"].is_a?(String)

    borders = region["borders"]
    unless borders.is_a?(Array) && borders.all?(String)
      raise Error, "region #{code.inspect} needs a list of border codes"
    end

    borders.dup.freeze
  end

  def check_borders(graph)
    graph.each do |code, borders|
      raise Error, "region #{code.inspect} lists a border twice" if borders.uniq.size != borders.size

      borders.each do |other|
        raise Error, "region #{code.inspect} borders itself" if other == code
        raise Error, "region #{code.inspect} borders unknown region #{other.inspect}" unless graph.key?(other)
        raise Error, "border #{code}-#{other} is not mutual" unless graph[other].include?(code)
      end
    end
  end
  private_class_method :borders_of, :check_borders
end
