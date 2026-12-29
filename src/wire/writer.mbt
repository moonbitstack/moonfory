// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Where a value goes: a buffer, the configuration it is written under, and
/// the table of what has already been sent.
pub(all) struct Writer {
  /// The bytes so far.
  buf : Buffer
  /// What this message is written under.
  config : Config
  /// The caller's key for a shared value, and the reference id it was given.
  refs : Map[Int32, Int32]
  /// The next reference id.
  mut next_ref : Int32
  /// The key handed to the next unnamed tracked value.
  mut fresh : Int32
}

///|
/// A writer with nothing in it.
pub fn Writer::new(
  config~ : Config = Config::new(),
  buffer~ : Buffer = Buffer(),
) -> Writer {
  { buf: buffer, config, refs: Map([]), next_ref: 0, fresh: -2, }
}

///|
/// The buffer being written into.
pub fn Writer::buffer(self : Writer) -> Buffer {
  self.buf
}

///|
/// The bytes written so far.
pub fn Writer::bytes(self : Writer) -> Bytes {
  self.buf.to_bytes()
}

///|
/// How many bytes have been written.
pub fn Writer::length(self : Writer) -> Int32 {
  self.buf.length()
}

///|
/// One byte.
pub fn Writer::write_byte(self : Writer, v : Int32) -> Unit {
  self.buf.write_byte(v.to_byte())
}

///|
/// The header byte: the cross-language flag in bit 0.
pub fn Writer::write_head(self : Writer) -> Unit {
  self.write_byte(if self.config.xlang { 0x01 } else { 0x00 })
}

///|
/// A boolean: one byte, `1` or `0`.
pub fn Writer::write_bool(self : Writer, v : Bool) -> Unit {
  self.write_byte(if v { 1 } else { 0 })
}

///|
/// Eight bits, signed.
pub fn Writer::write_i8(self : Writer, v : Int32) -> Unit {
  self.write_byte(v)
}

///|
/// Eight bits, unsigned.
pub fn Writer::write_u8(self : Writer, v : Int32) -> Unit {
  self.write_byte(v)
}

///|
/// Sixteen bits, signed, little endian.
pub fn Writer::write_i16(self : Writer, v : Int32) -> Unit {
  @fixed.write_i16(self.buf, v, order=Little)
}

///|
/// Sixteen bits, unsigned, little endian.
pub fn Writer::write_u16(self : Writer, v : Int32) -> Unit {
  @fixed.write_u16(self.buf, v, order=Little)
}

///|
/// Thirty-two bits, signed, little endian.
pub fn Writer::write_i32(self : Writer, v : Int32) -> Unit {
  @fixed.write_i32(self.buf, v, order=Little)
}

///|
/// Thirty-two bits, unsigned, little endian.
pub fn Writer::write_u32(self : Writer, v : UInt32) -> Unit {
  @fixed.write_u32(self.buf, v, order=Little)
}

///|
/// Sixty-four bits, signed, little endian.
pub fn Writer::write_i64(self : Writer, v : Int64) -> Unit {
  @fixed.write_i64(self.buf, v, order=Little)
}

///|
/// Sixty-four bits, unsigned, little endian.
pub fn Writer::write_u64(self : Writer, v : UInt64) -> Unit {
  @fixed.write_u64(self.buf, v, order=Little)
}

///|
/// A single-precision float: IEEE 754 binary32, little endian.
pub fn Writer::write_f32(self : Writer, v : Float) -> Unit {
  @fixed.write_f32(self.buf, v, order=Little)
}

///|
/// A double-precision float: IEEE 754 binary64, little endian.
pub fn Writer::write_f64(self : Writer, v : Double) -> Unit {
  @fixed.write_f64(self.buf, v, order=Little)
}

///|
/// A base-128 unsigned varint of sixty-four bits.
pub fn Writer::write_var_u64(self : Writer, v : UInt64) -> Unit {
  @leb128.write(self.buf, v)
}

///|
/// A base-128 unsigned varint of thirty-two bits.
pub fn Writer::write_var_u32(self : Writer, v : UInt32) -> Unit {
  @leb128.write(self.buf, v.to_uint64())
}

///|
/// A zigzag-folded signed varint of sixty-four bits.
pub fn Writer::write_var_i64(self : Writer, v : Int64) -> Unit {
  @leb128.write(self.buf, @leb128.zigzag(v))
}

///|
/// A zigzag-folded signed varint of thirty-two bits.
pub fn Writer::write_var_i32(self : Writer, v : Int32) -> Unit {
  @leb128.write(self.buf, @leb128.zigzag(v.to_int64()))
}

///|
/// A tagged signed sixty-four-bit integer.
pub fn Writer::write_tagged_i64(self : Writer, v : Int64) -> Unit {
  if v >= -1_073_741_824L && v <= 1_073_741_823L {
    self.write_i32(v.to_int() << 1)
  } else {
    self.write_byte(0x01)
    self.write_i64(v)
  }
}

///|
/// A tagged unsigned sixty-four-bit integer.
pub fn Writer::write_tagged_u64(self : Writer, v : UInt64) -> Unit {
  if v <= 2_147_483_647UL {
    self.write_u32(v.to_uint() << 1)
  } else {
    self.write_byte(0x01)
    self.write_u64(v)
  }
}

///|
/// The string header varint: one byte while it fits in seven bits.
pub fn Writer::write_var_u36(self : Writer, v : UInt64) -> Unit {
  if v < 0x80UL {
    self.write_byte(v.to_int())
  } else {
    self.write_var_u64(v)
  }
}

///|
/// Write a string choosing Latin1 (encoding 0) when all code points are in
/// `[0, 0xFF]`, or UTF-8 (encoding 2) otherwise.
pub fn Writer::write_string(self : Writer, v : String) -> Unit {
  let chars = v.to_array()
  let mut is_latin1 = true
  for c in chars {
    if c.to_int() > 0xFF {
      is_latin1 = false
      break
    }
  }
  if is_latin1 {
    self.write_var_u36((chars.length().to_uint64() << 2) | 0UL)
    for c in chars {
      self.buf.write_byte(c.to_int().to_byte())
    }
  } else {
    let bytes = @utf8.encode(v)
    self.write_var_u36((bytes.length().to_uint64() << 2) | 2UL)
    self.buf.write_bytesview(bytes)
  }
}

///|
/// Bytes with their length in front.
pub fn Writer::write_binary(self : Writer, v : Bytes) -> Unit {
  self.write_var_u32(v.length().reinterpret_as_uint())
  self.buf.write_bytesview(v)
}

///|
/// Raw bytes view without a length prefix.
pub fn Writer::write_bytes(self : Writer, v : Bytes) -> Unit {
  self.buf.write_bytesview(v)
}

///|
/// Raw bytes view without a length prefix.
pub fn Writer::write_bytesview(self : Writer, v : BytesView) -> Unit {
  self.buf.write_bytesview(v)
}

///|
/// A type ID byte.
pub fn Writer::write_type_id(self : Writer, t : TypeId) -> Unit {
  self.write_byte(t.code())
}

///|
/// A type ID byte and the user type ID that follows it.
pub fn Writer::write_user_type(self : Writer, t : TypeId, user : Int32) -> Unit {
  self.write_byte(t.code())
  self.write_var_u32(user.reinterpret_as_uint())
}

///|
/// The null flag: `0xFD` for null, `0xFF` for non-null.
pub fn Writer::write_null_flag(self : Writer, is_null : Bool) -> Unit {
  self.write_byte(if is_null { 0xFD } else { 0xFF })
}

///|
/// The key the root value is tracked under when tracking is on.
pub let root_key : Int32 = -1

///|
/// Write a reference to a previously written value, or return `false` if unknown.
pub fn Writer::write_ref(self : Writer, key : Int32) -> Bool {
  match self.refs.get(key) {
    Some(id) => {
      self.write_byte(0xFE)
      self.write_var_u32(id.reinterpret_as_uint())
      true
    }
    None => false
  }
}

///|
/// Write the flag for an unnamed tracked value, reserving its reference id.
pub fn Writer::write_fresh(self : Writer) -> Unit {
  let id = self.next_ref
  self.refs.set(self.fresh, id)
  self.fresh = self.fresh - 1
  self.next_ref = id + 1
  self.write_byte(0x00)
}

///|
/// Write the envelope of a value that may be shared, returning `true` when its
/// body still needs to be emitted.
pub fn Writer::write_tracked(self : Writer, key : Int32) -> Bool {
  match self.refs.get(key) {
    Some(id) => {
      self.write_byte(0xFE)
      self.write_var_u32(id.reinterpret_as_uint())
      false
    }
    None => {
      let id = self.next_ref
      self.refs.set(key, id)
      self.next_ref = id + 1
      self.write_byte(0x00)
      true
    }
  }
}
