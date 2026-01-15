import bit_splitter.{
  type BitSplitter, BitSplitter, EmptyBitSplitter, SpanBitstring, new, split,
  split_after, split_all, split_before,
}
import gleam/bit_array
import gleam/int
import gleam/result
import gleeunit

const fs = <<28>>

const gs = <<29>>

const rs = <<30>>

const us = <<31>>

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn new_empty_test() {
  let splitter = new([])

  assert splitter == EmptyBitSplitter
}

pub fn new_with_empty_pattern_test() {
  let splitter = new([<<>>])

  assert splitter == EmptyBitSplitter
}

pub fn new_with_multiple_empty_pattern_test() {
  let splitter = new([<<>>, <<>>, <<>>])

  assert splitter == EmptyBitSplitter
}

pub fn new_with_one_pattern_test() {
  let splitter = new([<<0>>])

  assert splitter == BitSplitter([#(<<0>>, 8)])
}

pub fn new_with_multiple_pattern_one_empty_test() {
  let splitter = new([<<0>>, <<>>, <<2>>])

  assert splitter == BitSplitter([#(<<0>>, 8), #(<<2>>, 8)])
}

pub fn split_on_rs_control_test() {
  let splitter = new([rs])
  let result =
    split(splitter, <<"This has an RS control", 30, "in the middle">>, 8)

  assert result == #(<<"This has an RS control">>, rs, <<"in the middle">>)
}

pub fn split_on_any_separator_controls_test() {
  let splitter = new([fs, gs, rs, us])
  let result =
    split(splitter, <<"This has an RS control", 30, "in the middle">>, 8)

  assert result == #(<<"This has an RS control">>, rs, <<"in the middle">>)
}

pub fn split_on_byte_with_null_low_nibble_test() {
  let null_nibble = bit_splitter.new([<<0:size(4)>>])
  let result =
    bit_splitter.split_with_offset(
      null_nibble,
      <<1, 2, 4, 8, 16, 32, 64, 128>>,
      8,
      4,
      SpanBitstring,
    )

  assert result == #(<<1, 2, 4, 8>>, <<16>>, <<32, 64, 128>>)
}

pub fn split_on_event_byte_test() {
  let null_bit = bit_splitter.new([<<0:size(1)>>])
  let result =
    bit_splitter.split_with_offset(
      null_bit,
      <<1, 3, 5, 7, 11, 12, 13, 17>>,
      8,
      7,
      SpanBitstring,
    )

  assert result == #(<<1, 3, 5, 7, 11>>, <<12>>, <<13, 17>>)
}

pub fn split_all_on_fs_control_test() {
  let splitter = new([fs])
  let source = <<"These are", 28, "each separate", 28, "files", 28, "", 28>>
  let result = split_all(splitter, source, 8)

  assert result == [<<"These are">>, <<"each separate">>, <<"files">>, <<>>]
}

pub fn split_on_null_high_nibble_test() {
  let splitter = new([<<0:size(4)>>])
  let result = split(splitter, <<16, 3, 25, 88>>, 8)
  // 0001 0000,0000 0011,0001 1001,0101 1000
  //           ^^^^
  // 0001 0000|0000|0011 0001,1001 0101,1000
  //        16| 0/4|       49,      149. 8/4

  assert result == #(<<16>>, <<0:size(4)>>, <<49, 149, 8:size(4)>>)
}

pub fn split_before_on_null_high_nibble_test() {
  let splitter = new([<<0:size(4)>>])
  let result = split_before(splitter, <<16, 3, 25, 88>>, 8)
  // 0001 0000,0000 0011,0001 1001,0101 1000
  //           ^^^^
  // 0001 0000|0000 0011,0001 1001,0101 1000
  //        16|        3,       25,       88

  assert result == #(<<16>>, <<3, 25, 88>>)
}

pub fn split_after_on_null_nibble_test() {
  let splitter = new([<<0:size(4)>>])
  let result = split_after(splitter, <<16, 3, 25, 88>>, 4)
  // 0001 0000,0000 0011,0001 1001,0101 1000
  //      ^^^^
  // 0001 0000|0000 0011,0001 1001,0101 1000
  //        16|        3,       25,       88

  assert result == #(<<16>>, <<3, 25, 88>>)
}

pub fn split_on_double_null_nibble_test() {
  let splitter = new([<<0>>])
  let result = split(splitter, <<16, 3, 25, 88>>, 4)
  // 0001 0000,0000 0011,0001 1001,0101 1000
  //      ^^^^^^^^^
  // 0001|0000 0000|0011 0001,1001 0101,1000
  //  1/4|        0|       49,      149. 8/4

  assert result == #(<<1:size(4)>>, <<0>>, <<49, 149, 8:size(4)>>)
}

pub fn split_on_bits_test() {
  let splitter = new([<<0b11100011, 0b1:size(1)>>])
  let result =
    split(
      splitter,
      <<0b01110010, 0b00110110, 0b01110001, 0b11000100, 0b00111001>>,
      1,
    )
  // 01110010,00110110,  0 11100011,  1 000100,00111001
  //                       ^^^^^^^^^^^^
  // 01110010,00110110,  0|11100011,  1|00010000,111001
  //      114,      54,0/1|     227,1/1|      16,  57/6

  assert result
    == #(<<114, 54, 0:size(1)>>, <<227, 1:size(1)>>, <<16, 57:size(6)>>)
}

// NBT

type SplitOn {
  AnyByte(a: BitSplitter, mb: BitSplitter)
  MultiByte(a: BitSplitter, mb: BitSplitter)
}

pub fn decode_mutf8(source: BitArray) -> Result(String, String) {
  let a_splitter = new([<<0b0:size(1), 0b11:size(2)>>])
  let mb_splitter = new([<<0b11:size(2)>>])

  do_decode_mutf8(source, <<>>, MultiByte(a: a_splitter, mb: mb_splitter))
}

fn do_decode_mutf8(
  source: BitArray,
  into: BitArray,
  split_on: SplitOn,
) -> Result(String, String) {
  case split_on, source {
    // 1-byte
    MultiByte(a:, mb:), suffix ->
      case split_before(mb, suffix, 8) {
        #(all_monobytes, <<>>) ->
          bit_array.append(into, all_monobytes)
          |> bit_array.to_string
          |> result.map_error(fn(_) { "Failed to convert mutf8 bytes to utf8" })

        #(some_monobytes, suffix) ->
          do_decode_mutf8(
            suffix,
            bit_array.append(into, some_monobytes),
            AnyByte(a:, mb:),
          )
      }

    AnyByte(a:, mb:), <<>> -> do_decode_mutf8(<<>>, into, MultiByte(a:, mb:))

    AnyByte(a:, mb:), <<0:size(1), z:size(7), suffix:bits>> ->
      // First byte is a 1-byte character
      // Next cycle we will split before the next multibyte char
      do_decode_mutf8(
        suffix,
        bit_array.append(into, <<0:size(1), z:size(7)>>),
        MultiByte(a:, mb:),
      )

    // Null
    AnyByte(a:, mb:), <<0xC0, 0x80, suffix:bits>> ->
      do_decode_mutf8(
        suffix,
        bit_array.append(into, <<"\u{0000}">>),
        AnyByte(a:, mb:),
      )

    // 2-byte
    AnyByte(a:, mb:), <<0b110:size(3), z:size(13), suffix:bits>> ->
      // 110yyyyy 10zzzzzz
      do_decode_mutf8(
        suffix,
        bit_array.append(into, <<
          0b110:size(3),
          z:size(13),
        >>),
        AnyByte(a:, mb:),
      )

    // 6-byte
    // The 3-byte starts with the same 4 bits so we check this first 
    AnyByte(a:, mb:),
      <<
        0xEDA:size(12),
        v:size(4),
        0b10:size(2),
        w:size(4),
        x:size(2),
        0xEDB:size(12),
        y:size(4),
        0b10:size(2),
        z:size(6),
        suffix:bits,
      >>
    -> {
      //  
      // into
      // 11110ttt 10uuwwww 10xxyyyy 10zzzzzz
      //
      // The 4 v-bits need 1 adding and are then cast to 5 bits in case of overflow
      // We then need to unpack them to t and u so that they can be re-packed into
      // the final bytes
      let assert <<t:size(3), u:size(2)>> = <<{ v + 1 }:size(5)>>
      do_decode_mutf8(
        suffix,
        bit_array.append(into, <<
          0b11110:size(5),
          t:size(3),
          0b10:size(2),
          u:size(2),
          w:size(4),
          0b10:size(2),
          x:size(2),
          y:size(4),
          0b10:size(2),
          z:size(6),
        >>),
        AnyByte(a:, mb:),
      )
    }

    // 3-byte
    // Same as utf8, we will match the entire pattern though to be sure
    AnyByte(a:, mb:), <<0xE:size(4), z:size(20), suffix:bits>> ->
      // 1110xxxx 10yyyyyy 10zzzzzz
      do_decode_mutf8(
        suffix,
        bit_array.append(into, <<0xE:size(4), z:size(20)>>),
        AnyByte(a:, mb:),
      )

    // Anything else is a conversion failure
    _, <<x, y, z>> ->
      Error(
        "Failed to convert mutf8 to utf8. 3 bytes left : <<"
        <> int.to_string(x)
        <> ", "
        <> int.to_string(y)
        <> ", "
        <> int.to_string(z)
        <> ">>",
      )

    _, <<x, y, z, _rest:bits>> ->
      Error(
        "Failed to convert mutf8 to utf8. Next 3 bytes : <<"
        <> int.to_string(x)
        <> ", "
        <> int.to_string(y)
        <> ", "
        <> int.to_string(z)
        <> ", ..>>",
      )

    _, <<y, z>> ->
      Error(
        "Failed to convert mutf8 to utf8. 2 bytes left : <<"
        <> int.to_string(y)
        <> ", "
        <> int.to_string(z)
        <> ">>",
      )

    _, <<z>> ->
      Error(
        "Failed to convert mutf8 to utf8. One byte left : <<"
        <> int.to_string(z)
        <> ">>",
      )

    _, _ ->
      Error(
        "Failed to convert mutf8 to utf8 : This error should be unreachable!",
      )
  }
}

pub fn split_nbt_test() {
  let source = <<
    "Hello, ",
    0xed959c:size(24),
    0xeab5ad:size(24),
    0xec96b4:size(24),
    0xeba19c:size(24),
    " hello again ",
    0xc080:size(16),
    0xeda081edb088:size(48),
    0xebacb8:size(24),
    0xec9e90:size(24),
    0xec97b4:size(24),
    0xec9db4:size(24),
    0xec9790:size(24),
    0xec9a94:size(24),
  >>
  let assert Ok(result) = decode_mutf8(source)

  assert result == "Hello, 한국어로 hello again \u{0000}𐐈문자열이에요"
}

pub fn split_nbt_utf8_only_test() {
  let source = <<"Hello, Joe!">>
  let assert Ok(result) = decode_mutf8(source)

  assert result == "Hello, Joe!"
}
