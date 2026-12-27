# Sets of region numbers. The search is generic over the set type, so that maps of
# up to 64 or 128 regions are compiled to plain machine-integer operations, and
# only larger ones pay for a heap-allocated set.
module Hamiltonian
  # An immutable set of any size. It offers the same operators as UInt64/UInt128.
  struct WideSet
    getter words : Slice(UInt64)

    def_equals_and_hash words

    def initialize(@words : Slice(UInt64))
    end

    def self.empty(size : Int32) : self
      new(Slice(UInt64).new((size + 63) // 64, 0_u64))
    end

    def &(other : WideSet) : WideSet
      WideSet.new(Slice.new(words.size) { |i| words[i] & other.words[i] })
    end

    def |(other : WideSet) : WideSet
      WideSet.new(Slice.new(words.size) { |i| words[i] | other.words[i] })
    end

    def ^(other : WideSet) : WideSet
      WideSet.new(Slice.new(words.size) { |i| words[i] ^ other.words[i] })
    end

    def ~ : WideSet
      WideSet.new(Slice.new(words.size) { |i| ~words[i] })
    end

    def popcount : Int32
      words.sum(0, &.popcount.to_i32)
    end

    def trailing_zeros_count : Int32
      words.each_with_index do |word, i|
        return i * 64 + word.trailing_zeros_count.to_i32 unless word == 0
      end
      words.size * 64
    end

    def with(i : Int32) : WideSet
      copy = words.dup
      copy[i // 64] |= 1_u64 << (i % 64)
      WideSet.new(copy)
    end

    def empty? : Bool
      words.all?(&.zero?)
    end
  end

  module Bits
    def self.with(set : T, i : Int32) : T forall T
      {% if T == WideSet %}
        set.with(i)
      {% else %}
        set | (T.new(1) << i)
      {% end %}
    end

    def self.empty?(set : T) : Bool forall T
      {% if T == WideSet %}
        set.empty?
      {% else %}
        set == 0
      {% end %}
    end

    def self.includes?(set : T, i : Int32) : Bool forall T
      !empty?(set & self.with(set ^ set, i))
    end

    # Yields each member of the set in increasing order.
    def self.each(set : T, & : Int32 ->) forall T
      until empty?(set)
        i = set.trailing_zeros_count.to_i32
        yield i
        set ^= self.with(set ^ set, i)
      end
    end
  end
end
