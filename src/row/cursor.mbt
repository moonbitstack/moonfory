// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn read_fixed(ty : RowType, view : BytesView, at : Int32) -> RowValue {
  match ty {
    Bool => RowValue::Bool(view.at(at).to_int() != 0)
    Int8 => RowValue::Int8(@fixed.read_i8(view, at~).unwrap_or(0))
    Int16 =>
      RowValue::Int16(@fixed.read_i16(view, at~, order=Little).unwrap_or(0))
    Int32 =>
      RowValue::Int32(@fixed.read_i32(view, at~, order=Little).unwrap_or(0))
    Int64 =>
      RowValue::Int64(@fixed.read_i64(view, at~, order=Little).unwrap_or(0L))
    Float32 =>
      RowValue::Float32(
        Float::to_double(
          @fixed.read_f32(view, at~, order=Little).unwrap_or(0.0),
        ),
      )
    Float64 =>
      RowValue::Float64(@fixed.read_f64(view, at~, order=Little).unwrap_or(0.0))
    Timestamp =>
      RowValue::Timestamp(
        @fixed.read_i64(view, at~, order=Little).unwrap_or(0L),
      )
    Date =>
      RowValue::Date(@fixed.read_i32(view, at~, order=Little).unwrap_or(0))
    Duration =>
      RowValue::Duration(@fixed.read_i64(view, at~, order=Little).unwrap_or(0L))
    _ => RowValue::Null
  }
}

///|
fn read_variable(
  ty : RowType,
  view : BytesView,
  base : Int32,
  size : Int32,
) -> RowValue raise {
  match ty {
    String =>
      RowValue::String(
        @utf8.decode(view.exact_view(start=base, end=base + size)),
      )
    Binary =>
      RowValue::Binary(view.exact_view(start=base, end=base + size).to_owned())
    Array(et) => {
      let count = read_u64(view, base).to_int()
      let nbit = (count + 63) / 64 * 8
      let region = base + 8 + nbit
      let mut running = 0
      let items : Array[RowValue] = []
      for j in 0..<count {
        if bitmap_bit(view, base + 8, j) {
          items.push(RowValue::Null)
          running = running + row_width(et)
        } else if is_fixed(et) {
          items.push(read_fixed(et, view, region + running))
          running = running + row_width(et)
        } else {
          let (boff, bsz) = unpack_slot(view, region + running)
          running = running + 8
          items.push(read_variable(et, view, boff, bsz))
        }
      }
      RowValue::Array(items)
    }
    Map(k, vv) => {
      let ks = read_u64(view, base).to_int()
      let kvals = match read_variable(Array(k), view, base + 8, ks) {
        Array(a) => a
        _ => []
      }
      let vvals = match
        read_variable(Array(vv), view, base + 8 + ks, size - 8 - ks) {
        Array(a) => a
        _ => []
      }
      let pairs : Array[(RowValue, RowValue)] = []
      for j in 0..<kvals.length() {
        pairs.push((kvals[j], vvals[j]))
      }
      RowValue::Map(pairs)
    }
    Struct(fs) => {
      let cur = RowCursor::new(view, RowSchema::new(fs), base~)
      let vals : Array[RowValue] = []
      for j in 0..<fs.length() {
        vals.push(cur.get_field(j))
      }
      RowValue::Struct(vals)
    }
    _ => RowValue::Null
  }
}

///|
/// Zero-deserialization random-access cursor over one binary row.
pub struct RowCursor {
  view : BytesView
  schema : RowSchema
  bitmap_size : Int32
  fixed : Int32
  base : Int32
}

///|
/// Open a cursor over a row's bytes.
pub fn RowCursor::new(
  view : BytesView,
  schema : RowSchema,
  base~ : Int32 = 0,
) -> RowCursor {
  let n = schema.fields.length()
  let bitmap_size = (n + 63) / 64 * 8
  { view, schema, bitmap_size, fixed: bitmap_size + n * 8, base, }
}

///|
/// Number of fields in the row.
pub fn RowCursor::length(self : RowCursor) -> Int32 {
  self.schema.fields.length()
}

///|
/// Whether field `i` is null.
pub fn RowCursor::is_null(self : RowCursor, i : Int32) -> Bool {
  bitmap_bit(self.view, self.base, i)
}

///|
fn RowCursor::slot_at(self : RowCursor, i : Int32) -> Int32 {
  self.base + self.bitmap_size + i * 8
}

///|
/// Read field `i` as a boxed `RowValue` (also accessible via `cur[i]`).
#alias("_[_]")
pub fn RowCursor::get_field(self : RowCursor, i : Int32) -> RowValue raise {
  if self.is_null(i) {
    return RowValue::Null
  }
  let ty = self.schema.fields[i].ty
  let slot = self.slot_at(i)
  if is_fixed(ty) {
    read_fixed(ty, self.view, slot)
  } else {
    let (off, sz) = unpack_slot(self.view, slot)
    read_variable(ty, self.view, off, sz)
  }
}

///|
/// Unboxed `Bool` read for field `i`.
pub fn RowCursor::get_bool(self : RowCursor, i : Int32) -> Bool {
  self.view.at(self.slot_at(i)).to_int() != 0
}

///|
/// Unboxed `Int8` read for field `i`.
pub fn RowCursor::get_i8(self : RowCursor, i : Int32) -> Int32 {
  @fixed.read_i8(self.view, at=self.slot_at(i)).unwrap_or(0)
}

///|
/// Unboxed `Int16` read for field `i`.
pub fn RowCursor::get_i16(self : RowCursor, i : Int32) -> Int32 {
  @fixed.read_i16(self.view, at=self.slot_at(i), order=Little).unwrap_or(0)
}

///|
/// Unboxed `Int32` read for field `i` (zero heap allocation).
pub fn RowCursor::get_i32(self : RowCursor, i : Int32) -> Int32 {
  @fixed.read_i32(self.view, at=self.slot_at(i), order=Little).unwrap_or(0)
}

///|
/// Unboxed `Int64` read for field `i` (zero heap allocation).
pub fn RowCursor::get_i64(self : RowCursor, i : Int32) -> Int64 {
  @fixed.read_i64(self.view, at=self.slot_at(i), order=Little).unwrap_or(0L)
}

///|
/// Unboxed `Float` read for field `i` (zero heap allocation).
pub fn RowCursor::get_f32(self : RowCursor, i : Int32) -> Float {
  @fixed.read_f32(self.view, at=self.slot_at(i), order=Little).unwrap_or(0.0)
}

///|
/// Unboxed `Double` read for field `i` (zero heap allocation).
pub fn RowCursor::get_f64(self : RowCursor, i : Int32) -> Double {
  @fixed.read_f64(self.view, at=self.slot_at(i), order=Little).unwrap_or(0.0)
}

///|
/// Zero-copy `BytesView` for a variable-length `Binary` or `String` field.
pub fn RowCursor::get_bytes_view(self : RowCursor, i : Int32) -> BytesView {
  let (off, sz) = unpack_slot(self.view, self.slot_at(i))
  self.view.exact_view(start=off, end=off + sz)
}

///|
/// Decoded `StringView` for a `String` field.
pub fn RowCursor::get_str_view(self : RowCursor, i : Int32) -> StringView raise {
  @utf8.decode(self.get_bytes_view(i))[:]
}

///|
/// Open a zero-deserialization nested `RowCursor` for a `Struct` field.
pub fn RowCursor::get_struct_cursor(self : RowCursor, i : Int32) -> RowCursor? {
  if self.is_null(i) {
    return None
  }
  match self.schema.fields[i].ty {
    Struct(fs) => {
      let (off, _) = unpack_slot(self.view, self.slot_at(i))
      Some(RowCursor::new(self.view, RowSchema::new(fs), base=off))
    }
    _ => None
  }
}

///|
/// Zero-deserialization cursor over a nested `Array` field.
pub struct RowListCursor {
  view : BytesView
  elem : RowType
  base : Int32
  count : Int32
  bitmap_size : Int32
  region : Int32
}

///|
/// Open a `RowListCursor` for an `Array` field.
pub fn RowCursor::get_list_cursor(
  self : RowCursor,
  i : Int32,
) -> RowListCursor? {
  if self.is_null(i) {
    return None
  }
  match self.schema.fields[i].ty {
    Array(elem) => {
      let (base, _) = unpack_slot(self.view, self.slot_at(i))
      let count = read_u64(self.view, base).to_int()
      let bitmap_size = (count + 63) / 64 * 8
      Some({
        view: self.view,
        elem,
        base,
        count,
        bitmap_size,
        region: base + 8 + bitmap_size,
      })
    }
    _ => None
  }
}

///|
/// Number of elements in the array.
pub fn RowListCursor::length(self : RowListCursor) -> Int32 {
  self.count
}

///|
/// Whether element `j` is null.
pub fn RowListCursor::is_null(self : RowListCursor, j : Int32) -> Bool {
  bitmap_bit(self.view, self.base + 8, j)
}

///|
/// Random-access read of element `j`.
pub fn RowListCursor::get(self : RowListCursor, j : Int32) -> RowValue raise {
  if self.is_null(j) {
    return RowValue::Null
  }
  let pos = self.region + j * row_width(self.elem)
  if is_fixed(self.elem) {
    read_fixed(self.elem, self.view, pos)
  } else {
    let (boff, bsz) = unpack_slot(self.view, pos)
    read_variable(self.elem, self.view, boff, bsz)
  }
}

///|
/// Type alias matching the blueprint name for nested struct cursors.
pub type RowStructCursor = RowCursor
