// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One byte.
pub fn Reader::read_byte(self : Reader) -> Int32 raise {
  if self.at >= self.view.length() {
    raise Refused::Truncated(at=self.at, want=1, got=0)
  }
  let v = self.view.at(self.at).to_int()
  self.at = self.at + 1
  v
}

///|
/// Eight bits, signed.
pub fn Reader::read_i8(self : Reader) -> Int32 raise {
  let v = self.read_byte()
  if v >= 0x80 {
    v - 0x100
  } else {
    v
  }
}

///|
/// Eight bits, unsigned.
pub fn Reader::read_u8(self : Reader) -> Int32 raise {
  self.read_byte()
}

///|
/// A boolean: one byte, `0` or `1`.
pub fn Reader::read_bool(self : Reader) -> Bool raise {
  let at = self.at
  let v = self.read_byte()
  match v {
    0 => false
    1 => true
    _ => raise Refused::BadEncoding(at~, got=v)
  }
}

///|
/// Sixteen bits, signed, little endian.
pub fn Reader::read_i16(self : Reader) -> Int32 raise {
  match @fixed.read_i16(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=2, got=self.remaining())
    Some(v) => {
      self.at = self.at + 2
      v
    }
  }
}

///|
/// Sixteen bits, unsigned, little endian.
pub fn Reader::read_u16(self : Reader) -> Int32 raise {
  match @fixed.read_u16(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=2, got=self.remaining())
    Some(v) => {
      self.at = self.at + 2
      v
    }
  }
}

///|
/// Thirty-two bits, signed, little endian.
pub fn Reader::read_i32(self : Reader) -> Int32 raise {
  match @fixed.read_i32(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=4, got=self.remaining())
    Some(v) => {
      self.at = self.at + 4
      v
    }
  }
}

///|
/// Thirty-two bits, unsigned, little endian.
pub fn Reader::read_u32(self : Reader) -> UInt32 raise {
  match @fixed.read_u32(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=4, got=self.remaining())
    Some(v) => {
      self.at = self.at + 4
      v
    }
  }
}

///|
/// Sixty-four bits, signed, little endian.
pub fn Reader::read_i64(self : Reader) -> Int64 raise {
  match @fixed.read_i64(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=8, got=self.remaining())
    Some(v) => {
      self.at = self.at + 8
      v
    }
  }
}

///|
/// Sixty-four bits, unsigned, little endian.
pub fn Reader::read_u64(self : Reader) -> UInt64 raise {
  match @fixed.read_u64(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=8, got=self.remaining())
    Some(v) => {
      self.at = self.at + 8
      v
    }
  }
}

///|
/// A single-precision float, little endian.
pub fn Reader::read_f32(self : Reader) -> Float raise {
  match @fixed.read_f32(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=4, got=self.remaining())
    Some(v) => {
      self.at = self.at + 4
      v
    }
  }
}

///|
/// A double-precision float, little endian.
pub fn Reader::read_f64(self : Reader) -> Double raise {
  match @fixed.read_f64(self.view, at=self.at, order=Little) {
    None => raise Refused::Truncated(at=self.at, want=8, got=self.remaining())
    Some(v) => {
      self.at = self.at + 8
      v
    }
  }
}

///|
/// A base-128 unsigned varint.
pub fn Reader::read_var_u64(self : Reader) -> UInt64 raise {
  let at = self.at
  let (v, n) = @leb128.decode(self.view, at=self.at) catch {
    _ => raise Refused::Truncated(at~, want=1, got=self.remaining())
  }
  self.at = self.at + n
  v
}

///|
/// A base-128 unsigned varint of thirty-two bits.
pub fn Reader::read_var_u32(self : Reader) -> UInt32 raise {
  self.read_var_u64().to_uint()
}

///|
/// A zigzag-folded signed varint of sixty-four bits.
pub fn Reader::read_var_i64(self : Reader) -> Int64 raise {
  @leb128.unzigzag(self.read_var_u64())
}

///|
/// A zigzag-folded signed varint of thirty-two bits.
pub fn Reader::read_var_i32(self : Reader) -> Int32 raise {
  self.read_var_i64().to_int()
}

///|
/// A tagged signed sixty-four-bit integer.
pub fn Reader::read_tagged_i64(self : Reader) -> Int64 raise {
  let first = self.read_i32()
  if (first & 1) == 1 {
    self.read_i64()
  } else {
    first.to_int64() >> 1
  }
}

///|
/// A tagged unsigned sixty-four-bit integer.
pub fn Reader::read_tagged_u64(self : Reader) -> UInt64 raise {
  let first = self.read_u32()
  if (first & 1U) == 1U {
    self.read_u64()
  } else {
    first.to_uint64() >> 1
  }
}

///|
/// The string header varint: one byte fast path under 128.
pub fn Reader::read_var_u36(self : Reader) -> UInt64 raise {
  let at = self.at
  let v = self.read_byte()
  if v < 0x80 {
    v.to_uint64()
  } else {
    self.at = at
    self.read_var_u64()
  }
}

///|
/// Zero-copy slice of the next `n` bytes.
pub fn Reader::read_view(self : Reader, n : Int32) -> BytesView raise {
  if n < 0 {
    raise Refused::TooLarge(
      at=self.at,
      limit=self.config.graph.to_int64(),
      got=n.to_int64(),
    )
  }
  if self.remaining() < n {
    raise Refused::Truncated(at=self.at, want=n, got=self.remaining())
  }
  let out = self.view.exact_view(start=self.at, end=self.at + n)
  self.at = self.at + n
  out
}

///|
/// Owned copy of the next `n` bytes.
pub fn Reader::read_bytes(self : Reader, n : Int32) -> Bytes raise {
  self.read_view(n).to_owned()
}

///|
/// A string: reads the header, then decodes Latin1 (0), UTF-16LE (1) or UTF-8 (2).
pub fn Reader::read_string(self : Reader) -> String raise {
  let header = self.read_var_u36()
  let size = (header >> 2).to_int()
  let encoding = header & 3UL
  self.spend(size)
  let at = self.at
  let bytes = self.read_bytes(size)
  if encoding == 2UL {
    if self.config.check_string {
      @utf8.decode(bytes[:]) catch {
        _ => raise Refused::BadEncoding(at~, got=2)
      }
    } else {
      bytes.to_unchecked_string()
    }
  } else if encoding == 0UL {
    latin1(bytes)
  } else if encoding == 1UL {
    @utf16.decode(bytes[:], endianness=Little) catch {
      _ => raise Refused::BadEncoding(at~, got=1)
    }
  } else {
    raise Refused::BadEncoding(at=self.at, got=encoding.to_int())
  }
}

///|
fn latin1(bytes : Bytes) -> String {
  let out = StringBuilder()
  for i in 0..<bytes.length() {
    out.write_char(bytes.at(i).to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// Length-prefixed binary payload.
pub fn Reader::read_binary(self : Reader) -> Bytes raise {
  let n = self.read_var_u32().reinterpret_as_int()
  self.spend(n)
  self.read_bytes(n)
}

///|
/// A type ID byte.
pub fn Reader::read_type_id(self : Reader) -> TypeId raise {
  let at = self.at
  let v = self.read_byte()
  match TypeId::of(v) {
    Some(t) => t
    None => raise Refused::BadType(at~, got=v)
  }
}

///|
/// A type ID byte followed by its varint32 user type ID.
pub fn Reader::read_user_type(self : Reader) -> (TypeId, Int32) raise {
  let t = self.read_type_id()
  let user = self.read_var_u32().reinterpret_as_int()
  (t, user)
}

///|
/// The reference flag byte before a tracked or nullable value.
pub fn Reader::read_ref_flag(self : Reader) -> RefFlag raise {
  let at = self.at
  let v = self.read_i8()
  match v {
    -3 => Null
    -2 => {
      let id = self.read_var_u32().reinterpret_as_int()
      if id >= self.refs.length() {
        raise Refused::BadRef(at~, got=id)
      }
      Ref(id~)
    }
    -1 => NotNull
    0 => {
      let id = self.refs.length()
      if self.replay == 0 {
        self.refs.push(self.at)
      }
      RefValue(id~)
    }
    _ => raise Refused::BadEncoding(at~, got=v)
  }
}
