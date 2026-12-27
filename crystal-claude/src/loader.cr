require "json"

# Reading and validating the map file. Nothing here knows about routes.
module Loader
  class Error < Exception
  end

  struct Region
    include JSON::Serializable

    getter name : String
    getter borders : Array(String)
  end

  struct Document
    include JSON::Serializable

    getter states : Hash(String, Region)
  end

  # An undirected graph of regions. Region `i` has code `codes[i]` and borders
  # the regions listed in `neighbours[i]`.
  class Graph
    getter codes : Array(String)
    getter neighbours : Array(Array(Int32))
    @index : Hash(String, Int32)

    def initialize(borders : Hash(String, Array(String)))
      @codes = borders.keys
      index = {} of String => Int32
      @codes.each_with_index { |code, i| index[code] = i }
      @neighbours = @codes.map { |code| borders[code].map { |other| index[other] } }
      @index = index
    end

    def size : Int32
      codes.size
    end

    def index(code : String) : Int32
      @index[code]? || raise Error.new("unknown region '#{code}'")
    end

    # The map limited to the given regions, keeping only borders between them.
    def restrict(wanted : Array(String)) : Graph
      keep = Set(String).new
      wanted.each do |code|
        index(code)
        raise Error.new("region '#{code}' is listed twice") unless keep.add?(code)
      end

      Graph.new(wanted.to_h do |code|
        {code, neighbours[index(code)].map { |i| codes[i] }.select { |c| keep.includes?(c) }}
      end)
    end
  end

  def self.load(path : String) : Graph
    parse(File.read(path))
  rescue ex : IO::Error
    raise Error.new("cannot read #{path}: #{ex.message}")
  end

  def self.parse(json : String) : Graph
    regions = Document.from_json(json).states
    validate(regions)
    Graph.new(regions.transform_values(&.borders))
  rescue ex : JSON::ParseException
    # Includes JSON::SerializableError: a missing field or a value of the wrong type.
    raise Error.new("invalid map data: #{ex.message.to_s.lines.first?}")
  end

  private def self.validate(regions : Hash(String, Region)) : Nil
    raise Error.new("the map has no regions") if regions.empty?

    sets = regions.transform_values(&.borders.to_set)
    regions.each do |code, region|
      raise Error.new("'#{code}' lists a border twice") if sets[code].size != region.borders.size

      region.borders.each do |other|
        raise Error.new("'#{code}' borders itself") if other == code
        theirs = sets[other]? || raise Error.new("'#{code}' borders unknown region '#{other}'")
        raise Error.new("border '#{code}' - '#{other}' is not mutual") unless theirs.includes?(code)
      end
    end
  end
end
