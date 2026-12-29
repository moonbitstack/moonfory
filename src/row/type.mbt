// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The type of one field in a Fory standard row schema.
#derive(Eq, Debug)
pub(all) enum RowType {
  Bool
  Int8
  Int16
  Int32
  Int64
  Float32
  Float64
  String
  Binary
  /// Microseconds since the Unix epoch.
  Timestamp
  /// Days since the Unix epoch.
  Date
  /// A span of time, in microseconds.
  Duration
  Array(RowType)
  Map(RowType, RowType)
  Struct(Array[RowField])
}

///|
pub extend RowType with Eq::{not_equal, equal}

///|
pub extend RowType with Debug::{to_repr}

///|
/// One field of a row schema: name, type, and nullability.
#derive(Eq, Debug)
pub(all) struct RowField {
  name : String
  ty : RowType
  nullable : Bool
}

///|
pub extend RowField with Eq::{not_equal, equal}

///|
pub extend RowField with Debug::{to_repr}

///|
/// A row schema: ordered list of fields defining slot positions.
pub(all) struct RowSchema {
  fields : Array[RowField]
}

///|
/// Build a schema from an ordered list of fields.
pub fn RowSchema::new(fields : Array[RowField]) -> RowSchema {
  { fields, }
}

///|
/// Dynamic value written into or read out of a row.
#derive(Eq, Debug)
pub(all) enum RowValue {
  Null
  Bool(Bool)
  Int8(Int32)
  Int16(Int32)
  Int32(Int32)
  Int64(Int64)
  Float32(Double)
  Float64(Double)
  String(String)
  Binary(Bytes)
  Timestamp(Int64)
  Date(Int32)
  Duration(Int64)
  Array(Array[RowValue])
  Map(Array[(RowValue, RowValue)])
  Struct(Array[RowValue])
}

///|
pub extend RowValue with Eq::{not_equal, equal}

///|
pub extend RowValue with Debug::{to_repr}

///|
fn is_fixed(ty : RowType) -> Bool {
  match ty {
    Bool
    | Int8
    | Int16
    | Int32
    | Int64
    | Float32
    | Float64
    | Timestamp
    | Date
    | Duration => true
    _ => false
  }
}

///|
fn row_width(ty : RowType) -> Int32 {
  match ty {
    Bool | Int8 => 1
    Int16 => 2
    Int32 | Float32 | Date => 4
    Int64 | Float64 | Timestamp | Duration => 8
    _ => 8
  }
}

///|
fn align8(n : Int32) -> Int32 {
  (n + 7) / 8 * 8
}

///|
fn pad8(buf : Buffer) -> Unit {
  let rem = buf.length() % 8
  if rem != 0 {
    for _ in 0..<(8 - rem) {
      buf.write_byte(0)
    }
  }
}

///|
fn null_bitmap(count : Int32, nulls : Array[Bool]) -> Bytes {
  let nbit = (count + 63) / 64 * 8
  let bm : Array[Int32] = Array::make(nbit, 0)
  for j in 0..<count {
    if nulls[j] {
      let byte = j / 8
      let bit = j % 8
      bm[byte] = bm[byte] | (1 << bit)
    }
  }
  let out = Buffer()
  for b in bm {
    out.write_byte(b.to_byte())
  }
  out.to_bytes()
}

///|
fn bitmap_bit(view : BytesView, base : Int32, j : Int32) -> Bool {
  let byte = view.at(base + j / 8).to_int()
  (byte & (1 << (j % 8))) != 0
}

///|
fn read_u64(view : BytesView, at : Int32) -> UInt64 {
  let a = view.at(at).to_uint64()
  let b = view.at(at + 1).to_uint64() << 8
  let c = view.at(at + 2).to_uint64() << 16
  let d = view.at(at + 3).to_uint64() << 24
  let e = view.at(at + 4).to_uint64() << 32
  let f = view.at(at + 5).to_uint64() << 40
  let g = view.at(at + 6).to_uint64() << 48
  let h = view.at(at + 7).to_uint64() << 56
  a | b | c | d | e | f | g | h
}

///|
fn unpack_slot(view : BytesView, at : Int32) -> (Int32, Int32) {
  let pair = read_u64(view, at)
  let off = ((pair >> 32) & 0xffffffffUL).to_int()
  let sz = (pair & 0xffffffffUL).to_int()
  (off, sz)
}

///|
fn fits_struct(fs : Array[RowField], vals : Array[RowValue]) -> Bool {
  if vals.length() != fs.length() {
    return false
  }
  for i in 0..<fs.length() {
    match vals[i] {
      Null => ()
      _ => if !fits(fs[i].ty, vals[i]) { return false }
    }
  }
  true
}

///|
fn fits(ty : RowType, v : RowValue) -> Bool {
  match ty {
    Bool => v is Bool(_)
    Int8 => v is Int8(_)
    Int16 => v is Int16(_)
    Int32 => v is Int32(_)
    Int64 => v is Int64(_)
    Float32 => v is Float32(_)
    Float64 => v is Float64(_)
    String => v is String(_)
    Binary => v is Binary(_)
    Timestamp => v is Timestamp(_)
    Date => v is Date(_)
    Duration => v is Duration(_)
    Array(et) =>
      match v {
        Array(arr) => arr.all(fn(x) { x is Null || fits(et, x) })
        _ => false
      }
    Map(k, vv) =>
      match v {
        Map(pairs) =>
          pairs.all(fn(p) {
            (p.0 is Null || fits(k, p.0)) && (p.1 is Null || fits(vv, p.1))
          })
        _ => false
      }
    Struct(fs) =>
      match v {
        Struct(vals) => fits_struct(fs, vals)
        _ => false
      }
  }
}
