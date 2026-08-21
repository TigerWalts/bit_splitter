# bit_splitter

Split BitArrays of any bit size with BitArray sequences of any bit size. Uses pattern matching on a sliding window across the source bit array.

Based on [splitter](https://hex.pm/packages/splitter) [![Hex Docs](https://img.shields.io/badge/hex-docs-ffaff3)](https://hexdocs.pm/splitter/) which you should use instead if you are dealing with utf8 strings. On the Erlang target it uses a BIF.

If your splits are not dynamic then you should write your own pattern matching splitter. The resulting pattern matching tree will be more efficient than this.

<!-- 
[![Package Version](https://img.shields.io/hexpm/v/bit_splitter)](https://hex.pm/packages/bit_splitter)
[![Hex Docs](https://img.shields.io/badge/hex-docs-ffaff3)](https://hexdocs.pm/bit_splitter/)

```sh
gleam add bit_splitter@1
```
-->
```toml
# gleam.toml
[dependencies]
bit_splitter = { git = "git@github.com:TigerWalts/bit_splitter.git", ref = "master" }
```
```gleam
import bit_splitter

pub fn main() -> Nil {
  let separators = bit_splitter.new([<< 2:size(16) >>])

  bit_splitter.split(separators, << 1:size(16), 2:size(16), 3:size(16), 4:size(16) >>, 16)
  // #(<<0, 1>>, <<0, 2>>, <<0, 3, 0, 4>>)
```

<!-- Further documentation can be found at <https://hexdocs.pm/bit_splitter>. -->

## Development

```sh
gleam test  # Run the tests
```
