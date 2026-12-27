# The few set operations the finder needs, for both unsigned integers and sets
# too large for one.
struct WideSet
  getter words : Slice(UInt64)

  def initialize(@words : Slice(UInt64))
  end

  def |(other : WideSet) : WideSet
    WideSet.new(Slice.new(words.size) { |i| words[i] | other.words[i] })
  end

  def &(other : WideSet) : WideSet
    WideSet.new(Slice.new(words.size) { |i| words[i] & other.words[i] })
  end

  def ^(other : WideSet) : WideSet
    WideSet.new(Slice.new(words.size) { |i| words[i] ^ other.words[i] })
  end

  def_equals_and_hash @words
end

module Bits
  def self.empty(type : T.class, size : Int32) : T forall T
    T.zero
  end

  def self.empty(type : WideSet.class, size : Int32) : WideSet
    WideSet.new(Slice(UInt64).new((size + 63) // 64, 0_u64))
  end

  def self.single(type : T.class, size : Int32, i : Int32) : T forall T
    T.new(1) << i
  end

  def self.single(type : WideSet.class, size : Int32, i : Int32) : WideSet
    set = empty(type, size)
    set.words[i // 64] = 1_u64 << (i % 64)
    set
  end

  def self.count(set : Int::Unsigned) : Int32
    set.popcount.to_i
  end

  def self.count(set : WideSet) : Int32
    set.words.sum { |word| count(word) }
  end

  # Yields the members in increasing order.
  def self.each(set : Int::Unsigned, offset : Int32 = 0, & : Int32 ->) : Nil
    until set == 0
      yield offset + set.trailing_zeros_count.to_i
      set &= set &- 1
    end
  end

  def self.each(set : WideSet, & : Int32 ->) : Nil
    set.words.each_with_index do |word, i|
      each(word, i * 64) { |member| yield member }
    end
  end
end
