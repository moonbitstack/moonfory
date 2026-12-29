// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The five Apache Fory xlang MetaString compression encodings.
#derive(Eq, Debug)
pub(all) enum MetaEncoding {
  Utf8
  LowerSpecial
  LowerUpperDigitSpecial
  FirstToLowerSpecial
  AllToLowerSpecial
}

///|
pub extend MetaEncoding with Eq::{not_equal, equal}

///|
pub extend MetaEncoding with Debug::{to_repr}

///|
/// Numeric encoding code carried on the wire (bits 0..2).
pub fn MetaEncoding::code(self : MetaEncoding) -> Int32 {
  match self {
    Utf8 => 0
    LowerSpecial => 1
    LowerUpperDigitSpecial => 2
    FirstToLowerSpecial => 3
    AllToLowerSpecial => 4
  }
}

///|
/// Decode a wire encoding code into `MetaEncoding`.
pub fn MetaEncoding::of(code : Int32) -> MetaEncoding? {
  match code {
    0 => Some(Utf8)
    1 => Some(LowerSpecial)
    2 => Some(LowerUpperDigitSpecial)
    3 => Some(FirstToLowerSpecial)
    4 => Some(AllToLowerSpecial)
    _ => None
  }
}

///|
/// A compressed cross-language meta string (namespace, type name, field name).
#derive(Eq, Debug)
pub(all) struct MetaString {
  /// Original string value.
  text : String
  /// Selected compact encoding.
  encoding : MetaEncoding
  /// Encoded payload bytes.
  data : Bytes
}

///|
pub extend MetaString with Eq::{not_equal, equal}

///|
pub extend MetaString with Debug::{to_repr}

///|
fn is_lower_special(c : Int32) -> Bool {
  (c >= 97 && c <= 122) || c == 46 || c == 95 || c == 36 || c == 124
}

///|
fn is_luds(c : Int32) -> Bool {
  (c >= 97 && c <= 122) ||
  (c >= 65 && c <= 90) ||
  (c >= 48 && c <= 57) ||
  c == 46 ||
  c == 95
}

///|
fn enc_ls(c : Int32) -> Int32 {
  if c >= 97 && c <= 122 {
    c - 97
  } else if c == 46 {
    26
  } else if c == 95 {
    27
  } else if c == 36 {
    28
  } else {
    29
  }
}

///|
fn dec_ls(v : Int32) -> Char {
  if v <= 25 {
    (97 + v).unsafe_to_char()
  } else if v == 26 {
    '.'
  } else if v == 27 {
    '_'
  } else if v == 28 {
    '$'
  } else {
    '|'
  }
}

///|
fn enc_luds(c : Int32) -> Int32 {
  if c >= 97 && c <= 122 {
    c - 97
  } else if c >= 65 && c <= 90 {
    26 + (c - 65)
  } else if c >= 48 && c <= 57 {
    52 + (c - 48)
  } else if c == 46 {
    62
  } else {
    63
  }
}

///|
fn dec_luds(v : Int32) -> Char {
  if v <= 25 {
    (97 + v).unsafe_to_char()
  } else if v <= 51 {
    (65 + v - 26).unsafe_to_char()
  } else if v <= 61 {
    (48 + v - 52).unsafe_to_char()
  } else if v == 62 {
    '.'
  } else {
    '_'
  }
}

///|
fn pack_bits(vals : Array[Int32], width : Int32) -> Bytes {
  let total_bits = vals.length() * width
  let nbytes = (total_bits + 7) / 8
  let out : Array[Int32] = Array::make(nbytes, 0)
  for i in 0..<vals.length() {
    let v = vals[i]
    for b in 0..<width {
      let bit = (v >> (width - 1 - b)) & 1
      let pos = i * width + b
      out[pos / 8] = out[pos / 8] | (bit << (7 - pos % 8))
    }
  }
  let buf = Buffer()
  for byte in out {
    buf.write_byte(byte.to_byte())
  }
  buf.to_bytes()
}

///|
fn unpack_bits(data : BytesView, width : Int32, count : Int32) -> Array[Int32] {
  let vals : Array[Int32] = []
  for i in 0..<count {
    let mut v = 0
    for b in 0..<width {
      let pos = i * width + b
      let bit = (data.at(pos / 8).to_int() >> (7 - pos % 8)) & 1
      v = (v << 1) | bit
    }
    vals.push(v)
  }
  vals
}

///|
/// Choose the most compact MetaString encoding for `text` and encode it.
pub fn MetaString::encode(text : String) -> MetaString {
  let chars = text.to_array()
  if chars.length() == 0 {
    return { text, encoding: Utf8, data: @utf8.encode(""), }
  }
  let mut all_ls = true
  let mut all_luds = true
  let mut upper_count = 0
  let mut first_upper = false
  for i in 0..<chars.length() {
    let c = chars[i].to_int()
    if !is_lower_special(c) {
      all_ls = false
    }
    if !is_luds(c) {
      all_luds = false
    }
    if c >= 65 && c <= 90 {
      upper_count = upper_count + 1
      if i == 0 {
        first_upper = true
      }
    }
  }
  if all_ls {
    let vals = chars.map(fn(c) { enc_ls(c.to_int()) })
    return { text, encoding: LowerSpecial, data: pack_bits(vals, 5), }
  }
  let rest_ls = first_upper &&
    upper_count == 1 &&
    all_luds &&
    ({
      let mut ok = true
      for i in 1..<chars.length() {
        if !is_lower_special(chars[i].to_int()) {
          ok = false
          break
        }
      }
      ok
    })
  if rest_ls {
    let vals : Array[Int32] = [enc_ls(chars[0].to_int() + 32)]
    for i in 1..<chars.length() {
      vals.push(enc_ls(chars[i].to_int()))
    }
    return { text, encoding: FirstToLowerSpecial, data: pack_bits(vals, 5), }
  }
  if all_luds && upper_count > 0 {
    let vals : Array[Int32] = []
    let mut fits = true
    for c in chars {
      let code = c.to_int()
      if code >= 65 && code <= 90 {
        vals.push(30)
        vals.push(enc_ls(code + 32))
      } else if is_lower_special(code) {
        vals.push(enc_ls(code))
      } else {
        fits = false
        break
      }
    }
    if fits {
      let sz_all_lower = (vals.length() * 5 + 7) / 8
      let sz_luds = (chars.length() * 6 + 7) / 8
      if sz_all_lower < sz_luds {
        return { text, encoding: AllToLowerSpecial, data: pack_bits(vals, 5), }
      }
    }
  }
  if all_luds {
    let vals = chars.map(fn(c) { enc_luds(c.to_int()) })
    return { text, encoding: LowerUpperDigitSpecial, data: pack_bits(vals, 6), }
  }
  { text, encoding: Utf8, data: @utf8.encode(text), }
}

///|
/// Decode a `MetaString` payload back into its original string.
pub fn decode_meta_string(
  encoding : MetaEncoding,
  data : BytesView,
  char_count : Int32,
) -> String raise {
  match encoding {
    Utf8 =>
      @utf8.decode(data) catch {
        _ => raise Refused::BadEncoding(at=0, got=0)
      }
    LowerSpecial => {
      let vals = unpack_bits(data, 5, char_count)
      let out = StringBuilder()
      for v in vals {
        out.write_char(dec_ls(v))
      }
      out.to_string()
    }
    LowerUpperDigitSpecial => {
      let vals = unpack_bits(data, 6, char_count)
      let out = StringBuilder()
      for v in vals {
        out.write_char(dec_luds(v))
      }
      out.to_string()
    }
    FirstToLowerSpecial => {
      let vals = unpack_bits(data, 5, char_count)
      let out = StringBuilder()
      for i in 0..<vals.length() {
        let ch = dec_ls(vals[i])
        if i == 0 && ch >= 'a' && ch <= 'z' {
          out.write_char((ch.to_int() - 32).unsafe_to_char())
        } else {
          out.write_char(ch)
        }
      }
      out.to_string()
    }
    AllToLowerSpecial => {
      let vals = unpack_bits(data, 5, char_count)
      let out = StringBuilder()
      let mut i = 0
      while i < vals.length() {
        if vals[i] == 30 && i + 1 < vals.length() {
          let ch = dec_ls(vals[i + 1])
          out.write_char((ch.to_int() - 32).unsafe_to_char())
          i = i + 2
        } else {
          out.write_char(dec_ls(vals[i]))
          i = i + 1
        }
      }
      out.to_string()
    }
  }
}

///|
/// Write a `MetaString` frame: header `(byte_len << 3) | encoding`, symbol
/// count (for 5/6-bit modes), and packed bytes.
pub fn Writer::write_meta_string(self : Writer, ms : MetaString) -> Unit {
  let sym_count = match ms.encoding {
    AllToLowerSpecial => {
      let mut n = 0
      for c in ms.text.to_array() {
        let code = c.to_int()
        n = n + (if code >= 65 && code <= 90 { 2 } else { 1 })
      }
      n
    }
    _ => ms.text.to_array().length()
  }
  self.write_var_u32(
    ((ms.data.length() << 3) | ms.encoding.code()).reinterpret_as_uint(),
  )
  match ms.encoding {
    Utf8 => ()
    _ => self.write_var_u32(sym_count.reinterpret_as_uint())
  }
  self.write_bytes(ms.data)
}

///|
/// Read a `MetaString` frame written by `Writer::write_meta_string`.
pub fn Reader::read_meta_string(self : Reader) -> MetaString raise {
  let at = self.at
  let header = self.read_var_u32().reinterpret_as_int()
  let encoding = match MetaEncoding::of(header & 7) {
    Some(e) => e
    None => raise Refused::BadEncoding(at~, got=header & 7)
  }
  let byte_len = header >> 3
  self.spend(byte_len)
  let sym_count = match encoding {
    Utf8 => byte_len
    _ => self.read_var_u32().reinterpret_as_int()
  }
  let data = self.read_bytes(byte_len)
  let text = decode_meta_string(encoding, data[:], sym_count)
  { text, encoding, data, }
}
