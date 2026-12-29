// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Direct writer into a preallocated `@slice.MutByteSlice` avoiding a second
/// copy when writing flat/fixed-plus-variable rows.
pub struct RowWriter {
  slice : @slice.MutByteSlice
  schema : RowSchema
  bitmap_size : Int32
  fixed : Int32
  mut cursor : Int32
}

///|
/// Create a `RowWriter` backed by a preallocated `@slice.MutByteSlice`.
pub fn RowWriter::new(
  slice : @slice.MutByteSlice,
  schema : RowSchema,
) -> RowWriter {
  let n = schema.fields.length()
  let bitmap_size = (n + 63) / 64 * 8
  let fixed = bitmap_size + n * 8
  { slice, schema, bitmap_size, fixed, cursor: fixed, }
}

///|
/// Current written byte length.
pub fn RowWriter::length(self : RowWriter) -> Int32 {
  self.cursor
}

///|
fn RowWriter::slot_off(self : RowWriter, i : Int32) -> Int32 {
  self.bitmap_size + i * 8
}

///|
/// Mark field `i` as null in the bitmap.
pub fn RowWriter::set_null(
  self : RowWriter,
  i : Int32,
) -> Unit raise @slice.Refused {
  let byte_idx = i / 8
  let cur = self.slice.get_u8(byte_idx)
  self.slice.put_u8(byte_idx, cur | (1 << (i % 8)))
  self.slice.put_u64(self.slot_off(i), 0UL, order=Little)
}

///|
/// Write an unboxed `Bool` into field `i`.
pub fn RowWriter::set_bool(
  self : RowWriter,
  i : Int32,
  v : Bool,
) -> Unit raise @slice.Refused {
  self.slice.put_u8(self.slot_off(i), if v { 1 } else { 0 })
}

///|
/// Write an unboxed `Int32` into field `i`.
pub fn RowWriter::set_i32(
  self : RowWriter,
  i : Int32,
  v : Int32,
) -> Unit raise @slice.Refused {
  self.slice.put_i32(self.slot_off(i), v, order=Little)
}

///|
/// Write an unboxed `Int64` into field `i`.
pub fn RowWriter::set_i64(
  self : RowWriter,
  i : Int32,
  v : Int64,
) -> Unit raise @slice.Refused {
  self.slice.put_i64(self.slot_off(i), v, order=Little)
}

///|
/// Write an unboxed `Float` into field `i`.
pub fn RowWriter::set_f32(
  self : RowWriter,
  i : Int32,
  v : Float,
) -> Unit raise @slice.Refused {
  self.slice.put_f32(self.slot_off(i), v, order=Little)
}

///|
/// Write an unboxed `Double` into field `i`.
pub fn RowWriter::set_f64(
  self : RowWriter,
  i : Int32,
  v : Double,
) -> Unit raise @slice.Refused {
  self.slice.put_f64(self.slot_off(i), v, order=Little)
}

///|
/// Write variable bytes into the tail region and store `(offset << 32) | size` in slot `i`.
pub fn RowWriter::set_bytes(
  self : RowWriter,
  i : Int32,
  data : BytesView,
) -> Unit raise @slice.Refused {
  let off = self.cursor
  let sz = data.length()
  self.slice.copy_from(data, at=off)
  let aligned = align8(off + sz)
  for p in (off + sz)..<aligned {
    self.slice.put_u8(p, 0)
  }
  self.cursor = aligned
  let pair = (off.to_uint64() << 32) | sz.to_uint64()
  self.slice.put_u64(self.slot_off(i), pair, order=Little)
}

///|
/// Write a UTF-8 string into the tail region and store `(offset << 32) | size` in slot `i`.
pub fn RowWriter::set_str(
  self : RowWriter,
  i : Int32,
  s : String,
) -> Unit raise @slice.Refused {
  self.set_bytes(i, @utf8.encode(s)[:])
}

///|
/// Return the written prefix of the backing slice as an owned `Bytes`.
pub fn RowWriter::finish(self : RowWriter) -> Bytes {
  let full = self.slice.to_bytes()
  full.exact_view(start=0, end=self.cursor).to_owned()
}
