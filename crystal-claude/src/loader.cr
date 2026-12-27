# Reads and validates a map file in the `states.json` format.
require "json"

module Hamiltonian
  class LoadError < Exception
  end

  # An undirected map of regions. Regions are numbered 0...size in file order.
  class RegionMap
    getter codes : Array(String)
    getter neighbours : Array(Array(Int32))

    def initialize(@codes : Array(String), @neighbours : Array(Array(Int32)))
      @index = {} of String => Int32
      @codes.each_with_index { |code, i| @index[code] = i }
    end

    def size : Int32
      @codes.size
    end

    def index?(code : String) : Int32?
      @index[code]?
    end

    def index(code : String) : Int32
      index?(code) || raise LoadError.new("unknown region code: #{code}")
    end

    def adjacent?(a : String, b : String) : Bool
      @neighbours[index(a)].includes?(index(b))
    end

    # The map induced by the given regions: borders leading elsewhere are dropped.
    def restrict(wanted : Array(String)) : RegionMap
      keep = wanted.map { |code| index(code) }.uniq!.sort!
      renumber = {} of Int32 => Int32
      keep.each_with_index { |old, new| renumber[old] = new }
      RegionMap.new(
        keep.map { |i| @codes[i] },
        keep.map { |i| @neighbours[i].compact_map { |j| renumber[j]? } }
      )
    end
  end

  module Loader
    def self.load(path : String) : RegionMap
      parse(File.read(path))
    rescue ex : IO::Error
      raise LoadError.new("cannot read #{path}: #{ex.message}")
    end

    def self.parse(text : String) : RegionMap
      root = JSON.parse(text).as_h? || fail("top level must be an object")
      states = root["states"]?.try(&.as_h?) || fail(%("states" must be an object))

      codes = states.keys
      index = {} of String => Int32
      codes.each_with_index { |code, i| index[code] = i }

      neighbours = codes.map do |code|
        entry = states[code].as_h? || fail("#{code}: entry must be an object")
        entry["name"]?.try(&.as_s?) || fail(%(#{code}: "name" must be a string))
        borders = entry["borders"]?.try(&.as_a?) || fail(%(#{code}: "borders" must be an array))
        list = borders.map do |value|
          other = value.as_s? || fail("#{code}: border codes must be strings")
          fail("#{code}: borders itself") if other == code
          index[other]? || fail("#{code}: borders unknown region #{other}")
        end
        fail("#{code}: duplicate border") if list.uniq.size != list.size
        list
      end

      neighbours.each_with_index do |list, i|
        list.each do |j|
          fail("border #{codes[i]}-#{codes[j]} is not mutual") unless neighbours[j].includes?(i)
        end
      end

      RegionMap.new(codes, neighbours)
    rescue ex : JSON::ParseException
      raise LoadError.new("invalid JSON: #{ex.message}")
    end

    private def self.fail(message : String) : NoReturn
      raise LoadError.new(message)
    end
  end
end
