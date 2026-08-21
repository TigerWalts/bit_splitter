//// Split BitArrays of any bit size with BitArray sequences of any bit size.
////
//// Uses pattern matching on a sliding window across the source bit array.
////
//// Example:
////
//// ```gleam
//// let separators = bit_splitter.new([<< 2:size(16) >>])
//// bit_splitter.split(separators, << 1:size(16), 2:size(16), 3:size(16), 4:size(16) >>, 16)
//// // #(<<0, 1>>, <<0, 2>>, <<0, 3, 0, 4>>)
//// ```
////
//// Based on splitter [![Package Version](https://img.shields.io/hexpm/v/splitter)](https://hex.pm/packages/splitter) [![Hex Docs](https://img.shields.io/badge/hex-docs-ffaff3)](https://hexdocs.pm/splitter/) which you should use instead if you are dealing with utf8 strings

import gleam/bit_array
import gleam/int
import gleam/list

pub type BitSplitter {
  BitSplitter(List(#(BitArray, Int)))
  EmptyBitSplitter
}

pub type Return {
  SplitBitstring
  SpanBitstring
}

/// Create a new bit splitter for a given list of sub bit arrays to split on.
///
/// Sub bit arrays are checked in the order they are given so if 2 start with
/// the same bitstring then the longer one should come first.
///
/// Empty sub bit arrays are discarded.
///
pub fn new(patterns: List(BitArray)) -> BitSplitter {
  case list.filter(patterns, fn(p) { p != <<>> }) {
    [] -> EmptyBitSplitter
    patterns -> BitSplitter(pre_process(patterns))
  }
}

fn pre_process(patterns: List(BitArray)) -> List(#(BitArray, Int)) {
  list.map(patterns, fn(p) { #(p, bit_array.bit_size(p)) })
}

/// Use a bit splitter on a bit array to get the first match and return a tuple of
/// 3 bit arrays:
///
/// 1. The bit array before the split
/// 2. The bit array used to split
/// 3. The bit array after the split
///
/// A span is required in order to advance the search point over each
/// iteration. Using 1 will run the search starting at every bit. Using 8
/// will advance the search byte by byte. You should use a span that ensures
/// that your search remains aligned with your source data's elements.
///
/// Beware that splitting over source data that may have elements of differing
/// sizes could lead to invalid matches that start mid-element.
///
/// If the splitter has no bit arrays to match on at all then the tuple will
/// have empty bit arrays for the first 2 elements and then the source bit
/// array for the third.
///
/// Examples:
///
/// ```gleam
/// let null_byte = bit_splitter.new([<<0>>])
///
/// bit_splitter.split(null_byte, <<128, 64, 32, 16, 0, 4, 2, 1>>, 8)
/// // #(<<128, 64, 32, 16>>, <<0>>, <<4, 2, 1>>)
/// //                          ^
/// //                          splitter
/// //
/// // Split on the first zero value byte
///
/// let null_nibble = bit_splitter.new([<<0:size(4)>>])
///
/// bit_splitter.split(null_nibble, <<128, 64, 32, 16, 8, 4, 2, 1>>, 8)
/// // #(<<128, 64, 32, 16>>, <<0:size(4)>>, <<128, 64, 32, 1:size(4)>>)
/// //                          ^^^^^^^^^                   ^^^^^^^^^
/// //                          splitter               after is now mis-aligned
/// //
/// // Split on the first byte where the first 4 bits are zero (byte < 16)
/// // Note that the after bit array has a bit size that is no longer divisible
/// // by 8. When you split on a pattern that is not a multiple of
/// // your span then calling split on the bit array returned after the split
/// // will not be aligned.
///
/// bit_splitter.split(null_nibble, <<128, 64, 32, 16, 8, 4, 2, 1>>, 1)
/// // #(<<1:size(1)>>, <<0:size(4)>>, <<8, 4, 2, 1, 0, 128, 64, 1:size(3)>>)
/// //     ^^^^^^^^^      ^^^^^^^^^                              ^^^^^^^^^
/// //     |              |                            after is now mis-aligned
/// //     |              splitter
/// //     a sequence of 1 bit
/// //
/// // Split on the first 4 bits that are zero
/// // Here the split starts at the second bit in the first byte `0b10000000`
/// //                                                               ^^^^
/// ```
///
pub fn split(
  splitter: BitSplitter,
  source: BitArray,
  span: Int,
) -> #(BitArray, BitArray, BitArray) {
  case splitter {
    EmptyBitSplitter -> #(<<>>, <<>>, source)

    BitSplitter(patterns) -> do_split(patterns, source, span, patterns, 0)
  }
}

fn do_split(
  all_patterns: List(#(BitArray, Int)),
  source: BitArray,
  span: Int,
  patterns: List(#(BitArray, Int)),
  at: Int,
) -> #(BitArray, BitArray, BitArray) {
  case patterns {
    [] -> do_split(all_patterns, source, span, all_patterns, at + span)

    [#(pattern, match_size), ..patterns] ->
      case source {
        <<before:bits-size(at), window:bits-size(match_size), after:bits>>
          if window == pattern
        -> #(before, window, after)

        <<_before:bits-size(at), _after:bits>> ->
          do_split(all_patterns, source, span, patterns, at)

        _ -> #(source, <<>>, <<>>)
      }
  }
}

/// Split with an offset into the span of bits.
/// You will need to pass an offset value and a Return of either:
/// 
/// - SpanBitString : Return the entire span as the match
/// - SplitBitString : Return just the splitter's match (like a normal split)
/// 
/// Useful if you need to match a bitstring that packed inside your span
/// 
/// If the offest and size of the bitstring you are matching with exceeds the
/// span and you are returning a SpanBitstring then you will still get just the
/// span bitstring
/// 
/// Examples:
/// 
/// ```gleam
/// let null_nibble = bit_splitter.new([<<0:size(4)>>])
///
/// bit_splitter.split_with_offset(null_nibble, <<1, 2, 4, 8, 16, 32, 64, 128>>, 8, 4, SpanBitstring)
/// // #(<<1, 2, 4, 8>>, <<16>>, <<32, 64, 128>>)
/// //                      ^
/// //                      splitter is in the last 4 bits
/// //
/// // Split on the first byte that has 0b0000 for it's last 4 bytes
///
/// let null_bit = bit_splitter.new([<<0:size(1)>>])
/// 
/// bit_splitter.split_with_offset(null_bit, <<1, 3, 5, 7, 11, 12, 13, 17>>, 8, 7, SpanBitstring)
/// // #(<<1, 3, 5, 7, 11>>, <<12>>, <<13, 17>>)
/// //                          ^
/// //                          splitter is in the last bit
/// //
/// // Split on the first byte that has a zero for its last bit
pub fn split_with_offset(
  splitter: BitSplitter,
  source: BitArray,
  span: Int,
  offset: Int,
  return: Return,
) -> #(BitArray, BitArray, BitArray) {
  case splitter {
    EmptyBitSplitter -> #(<<>>, <<>>, source)

    BitSplitter(patterns) ->
      do_split_with_offset(patterns, source, span, offset, patterns, 0, return)
  }
}

fn do_split_with_offset(
  all_patterns: List(#(BitArray, Int)),
  source: BitArray,
  span: Int,
  offset: Int,
  patterns: List(#(BitArray, Int)),
  at: Int,
  return: Return,
) -> #(BitArray, BitArray, BitArray) {
  case patterns {
    [] ->
      do_split_with_offset(
        all_patterns,
        source,
        span,
        offset,
        all_patterns,
        at + span,
        return,
      )

    [#(pattern, match_size), ..patterns] -> {
      let onset = int.max(0, span - offset - match_size)
      case source {
        <<
          before:bits-size(at),
          offsetbits:bits-size(offset),
          window:bits-size(match_size),
          onsetbits:bits-size(onset),
          after:bits,
        >>
          if window == pattern
        ->
          case return {
            SpanBitstring -> #(
              before,
              <<offsetbits:bits, window:bits, onsetbits:bits>>,
              after,
            )

            SplitBitstring -> #(<<before:bits, offsetbits:bits>>, window, <<
              onsetbits:bits,
              after:bits,
            >>)
          }

        <<_before:bits-size(at), _offset:bits-size(offset), _after:bits>> ->
          do_split_with_offset(
            all_patterns,
            source,
            span,
            offset,
            patterns,
            at,
            return,
          )

        _ -> #(source, <<>>, <<>>)
      }
    }
  }
}

/// Use a bit splitter on a bit array to get the first match and return a tuple of
/// 2 bit arrays:
///
/// 1. The bit array before the split
/// 2. The bit array used to split and the rest of the bit array
///
/// A span is required in order to advance the search point over each
/// iteration. Using 1 will run the search starting at every bit. Using 8
/// will advance the search byte by byte. You should use a span that ensures
/// that your search remains aligned with your source data's elements.
///
/// Beware that splitting over source data that may have elements of differing
/// sizes could lead to invalid matches that start mid-element.
///
/// If the splitter has no bit arrays to match on at all then the tuple will
/// have empty bit arrays for the first 2 elements and then the source bit
/// array for the third.
///
/// Examples:
///
/// ```gleam
/// let null_byte = bit_splitter.new([<<0>>])
///
/// bit_splitter.split_before(null_byte, <<128, 64, 32, 16, 0, 4, 2, 1>>, 8)
/// // #(<<128, 64, 32, 16>>, <<0, 4, 2, 1>>)
/// //                          ^
/// //                          splitter
/// //
/// // Split on the first zero value byte
///
/// let null_nibble = bit_splitter.new([<<0:size(4)>>])
///
/// bit_splitter.split_before(null_nibble, <<128, 64, 32, 16, 8, 4, 2, 1>>, 8)
/// // #(<<128, 64, 32, 16>>, <<8, 4, 2, 1>>)
/// //                          ^
/// //                          splitter is the first 4 bits in this byte
/// //
/// // Split on the first byte where the first 4 bits are zero (byte < 16)
/// // Note that becasue our span is 8 bits and that we keep the split with
/// // the after sequence, the after sequence is still a multiple of 8 bits.
///
/// bit_splitter.split_before(null_nibble, <<128, 64, 32, 16, 8, 4, 2, 1>>, 1)
/// // #(<<1:size(1)>>, <<0, 128, 64, 32, 16, 8, 4, 1:size(7)>>)
/// //     ^^^^^^^^^      ^                         ^^^^^^^^^
/// //     |              |                         after is now mis-aligned
/// //     |              splitter is in the first 4 bytes
/// //     a sequence of 1 bit
/// //
/// // Split on the first 4 bits that are zero
/// // Here the split starts at the second bit in the first byte `0b10000000`
/// //                                                               ^^^^
/// ```
///
pub fn split_before(
  splitter: BitSplitter,
  source: BitArray,
  span: Int,
) -> #(BitArray, BitArray) {
  case splitter {
    EmptyBitSplitter -> #(<<>>, source)

    BitSplitter(patterns) ->
      do_split_before(patterns, source, span, patterns, 0)
  }
}

fn do_split_before(
  all_patterns: List(#(BitArray, Int)),
  source: BitArray,
  span: Int,
  patterns: List(#(BitArray, Int)),
  at: Int,
) -> #(BitArray, BitArray) {
  case patterns {
    [] -> do_split_before(all_patterns, source, span, all_patterns, at + span)

    [#(pattern, match_size), ..patterns] ->
      case source {
        <<before:bits-size(at), window:bits-size(match_size), after:bits>>
          if window == pattern
        -> #(before, <<window:bits, after:bits>>)

        <<_before:bits-size(at), _after:bits>> ->
          do_split_before(all_patterns, source, span, patterns, at)

        _ -> #(source, <<>>)
      }
  }
}

/// Use a bit splitter on a bit array to get the first match and return a tuple of
/// 2 bit arrays:
///
/// 1. The bit array before the split and the bit array used to split
/// 2. The bit array after the split
///
/// A span is required in order to advance the search point over each
/// iteration. Using 1 will run the search starting at every bit. Using 8
/// will advance the search byte by byte. You should use a span that ensures
/// that your search remains aligned with your source data's elements.
///
/// Beware that splitting over source data that may have elements of differing
/// sizes could lead to invalid matches that start mid-element.
///
/// If the splitter has no bit arrays to match on at all then the tuple will
/// have empty bit arrays for the first 2 elements and then the source bit
/// array for the third.
///
/// Examples:
///
/// ```gleam
/// let null_byte = bit_splitter.new([<<0>>])
///
/// bit_splitter.split_after(null_byte, <<128, 64, 32, 16, 0, 4, 2, 1>>, 8)
/// // #(<<128, 64, 32, 16, 0>>, <<4, 2, 1>>)
/// //                      ^
/// //                      splitter
/// //
/// // Split on the first zero value byte
///
/// let null_nibble = bit_splitter.new([<<0:size(4)>>])
///
/// bit_splitter.split_after(null_nibble, <<128, 64, 32, 16, 8, 4, 2, 1>>, 8)
/// // #(<<128, 64, 32, 16, 0:size(4)>>, <<128, 64, 32, 1:size(4)>>)
/// //                      ^^^^^^^^^                   ^^^^^^^^^
/// //                      splitter                   after is now mis-aligned
/// //
/// // Split on the first byte where the first 4 bits are zero (byte < 16)
/// // Note that both returned bit arrays have a bit size that is no longer
/// // divisible by 8. When you split on a pattern that is not a multiple of
/// // your span then calling split on the bit array returned after the split
/// // will not be aligned.
///
/// bit_splitter.split_after(null_nibble, <<128, 64, 32, 16, 8, 4, 2, 1>>, 1)
/// // #(<<16:size(5)>>, <<8, 4, 2, 1, 0, 128, 64, 1:size(3)>>)
/// //     ^^^^^^^^^^                              ^^^^^^^^^
/// //     |                                       after is now mis-aligned
/// //     splitter is the last 4 bits in this sequence
/// //
/// // Split on the first 4 bits that are zero
/// // Here the split starts at the second bit in the first byte `0b10000000`
/// //                                                               ^^^^
/// ```
///
pub fn split_after(
  splitter: BitSplitter,
  source: BitArray,
  span: Int,
) -> #(BitArray, BitArray) {
  case splitter {
    EmptyBitSplitter -> #(<<>>, source)

    BitSplitter(patterns) -> do_split_after(patterns, source, span, patterns, 0)
  }
}

fn do_split_after(
  all_patterns: List(#(BitArray, Int)),
  source: BitArray,
  span: Int,
  patterns: List(#(BitArray, Int)),
  at: Int,
) -> #(BitArray, BitArray) {
  case patterns {
    [] -> do_split_after(all_patterns, source, span, all_patterns, at + span)

    [#(pattern, match_size), ..patterns] ->
      case source {
        <<before:bits-size(at), window:bits-size(match_size), after:bits>>
          if window == pattern
        -> #(<<before:bits, window:bits>>, after)

        <<_before:bits-size(at), _after:bits>> ->
          do_split_after(all_patterns, source, span, patterns, at)

        _ -> #(source, <<>>)
      }
  }
}

/// Use a bit splitter on a bit array and return all the bit arrays in a list
///
/// Example:
/// ```gleam
/// let separators = bit_splitter.new([<<",":utf16>>, <<";":utf16>>])
///
/// bit_splitter.split_all(separators, <<"foo,bar;baz":utf16>>, 16)
/// // [<<0, 102, 0, 111, 0, 111>>, <<0, 98, 0, 97, 0, 114>>, <<0, 98, 0, 97, 0, 122>>]
/// // [<<"foo":utf16>>, <<"bar":utf16>>, <<"baz":utf16>>]
/// ```
///
pub fn split_all(
  splitter: BitSplitter,
  source: BitArray,
  span: Int,
) -> List(BitArray) {
  case splitter {
    EmptyBitSplitter -> [source]

    _ -> do_split_all(splitter, source, span, [])
  }
}

fn do_split_all(
  splitter: BitSplitter,
  source: BitArray,
  span: Int,
  into: List(BitArray),
) -> List(BitArray) {
  case split(splitter, source, span) {
    #(capture, _, <<>>) -> list.reverse([capture, ..into])
    #(capture, _, rest) -> do_split_all(splitter, rest, span, [capture, ..into])
  }
}
