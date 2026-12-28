require "json"

# Reads and validates a states file.
module Loader
  # Region code => codes of the regions that border it.
  alias Borders = Hash(String, Array(String))

  class Error < Exception
  end

  # The expected shape of the file. `JSON::Serializable` does the type checking
  # and ignores any extra fields.
  private struct Region
    include JSON::Serializable

    getter name : String
    getter borders : Array(String)
  end

  private struct Document
    include JSON::Serializable

    getter states : Hash(String, Region)
  end

  def self.load(path : String) : Borders
    parse(File.read(path))
  rescue ex : IO::Error
    raise Error.new("cannot read #{path}: #{ex.message}")
  end

  def self.parse(json : String) : Borders
    states = Document.from_json(json).states
    raise Error.new("no regions in data") if states.empty?

    borders = states.transform_values(&.borders)
    validate(borders)
    borders
  rescue ex : JSON::ParseException # also covers JSON::SerializableError
    raise Error.new("invalid data: #{ex.message.try(&.lines.first)}")
  end

  private def self.validate(borders : Borders) : Nil
    sets = borders.transform_values(&.to_set)

    borders.each do |code, neighbours|
      if sets[code].size != neighbours.size
        raise Error.new("#{code} lists a border more than once")
      end

      neighbours.each do |other|
        raise Error.new("#{code} borders itself") if other == code

        back = sets[other]?
        raise Error.new("#{code} borders unknown region #{other}") unless back
        unless back.includes?(code)
          raise Error.new("#{code} borders #{other}, but not the reverse")
        end
      end
    end
  end
end
