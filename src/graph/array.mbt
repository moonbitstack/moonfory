// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Write a dense primitive array (`BoolArray`..`Float64Array`).
fn write_dense(
  w : @wire.Writer,
  ty : @wire.TypeId,
  items : Array[Value],
) -> Unit raise {
  let element = match ty.element() {
    Some(t) => t
    None => raise @wire.Refused::BadType(at=w.length(), got=ty.code())
  }
  let size = match element.fixed_size() {
    Some(n) => n
    None => raise @wire.Refused::BadType(at=w.length(), got=ty.code())
  }
  w.write_var_u32((items.length() * size).reinterpret_as_uint())
  for item in items {
    match (element, item) {
      (Bool, Bool(b)) => w.write_bool(b)
      (Int8, Int(i)) => w.write_i8(i.to_int())
      (Int16, Int(i)) => w.write_i16(i.to_int())
      (Int32, Int(i)) => w.write_i32(i.to_int())
      (Int64, Int(i)) => w.write_i64(i)
      (UInt8, UInt(u)) => w.write_u8(u.reinterpret_as_int64().to_int())
      (UInt16, UInt(u)) => w.write_u16(u.reinterpret_as_int64().to_int())
      (UInt32, UInt(u)) => w.write_u32(u.to_uint())
      (UInt64, UInt(u)) => w.write_u64(u)
      (Float32, Float(d)) => w.write_f32(Float::from_double(d))
      (Float64, Float(d)) => w.write_f64(d)
      (_, _) =>
        raise @wire.Refused::Unsupported(
          kind="dense element \{element} of \{item.ty()}",
        )
    }
  }
}

///|
/// Read a dense primitive array as a `Value::List`.
fn read_dense(r : @wire.Reader, ty : @wire.TypeId) -> Value raise {
  let element = match ty.element() {
    Some(t) => t
    None => raise @wire.Refused::BadType(at=r.offset(), got=ty.code())
  }
  let size = match element.fixed_size() {
    Some(n) => n
    None => raise @wire.Refused::BadType(at=r.offset(), got=ty.code())
  }
  let bytes = r.read_var_u32().reinterpret_as_int()
  r.spend(bytes)
  let body = r.read_view(bytes)
  let items : Array[Value] = []
  let mut at = 0
  while at + size <= bytes {
    items.push(
      read_dense_unit(body.exact_view(start=at, end=at + size), element),
    )
    at = at + size
  }
  List(ty, items)
}

///|
fn read_dense_unit(unit : BytesView, element : @wire.TypeId) -> Value {
  match element {
    Bool => Bool(unit.at(0).to_int() != 0)
    Int8 => Int(fixed_int(unit, 1).to_int64())
    Int16 => Int(fixed_int(unit, 2).to_int64())
    Int32 => Int(fixed_int(unit, 4).to_int64())
    Int64 => Int(@fixed.read_i64(unit, order=Little).unwrap_or(0L))
    UInt8 => UInt(fixed_uint(unit, 1))
    UInt16 => UInt(fixed_uint(unit, 2))
    UInt32 => UInt(fixed_uint(unit, 4))
    UInt64 => UInt(@fixed.read_u64(unit, order=Little).unwrap_or(0UL))
    Float16 => Float(half(fixed_uint(unit, 2).to_int()))
    BFloat16 => Float(bfloat(fixed_uint(unit, 2).to_int()))
    Float32 =>
      Float(@fixed.read_f32(unit, order=Little).unwrap_or(0.0).to_double())
    Float64 => Float(@fixed.read_f64(unit, order=Little).unwrap_or(0.0))
    _ => Null
  }
}

///|
fn fixed_int(unit : BytesView, size : Int32) -> Int32 {
  let mut out = 0
  for i in 0..<size {
    out = out | (unit.at(i).to_int() << (i * 8))
  }
  if size < 4 && out >= 1 << (size * 8 - 1) {
    out - (1 << (size * 8))
  } else {
    out
  }
}

///|
fn fixed_uint(unit : BytesView, size : Int32) -> UInt64 {
  let mut out = 0UL
  for i in 0..<size {
    out = out |
      (unit.at(i).to_int().reinterpret_as_uint().to_uint64() << (i * 8))
  }
  out
}

///|
/// Write a dense `Float32Array` directly in little-endian layout (zero boxing).
pub fn write_f32_array(w : @wire.Writer, values : ArrayView[Float]) -> Unit {
  let n = values.length()
  w.write_type_id(Float32Array)
  w.write_var_u32((n * 4).reinterpret_as_uint())
  for v in values {
    w.write_f32(v)
  }
}

///|
/// Read a dense `Float32Array` payload as a zero-copy `@pod.PodView`.
pub fn read_f32_pod(r : @wire.Reader) -> @pod.PodView raise {
  let nbytes = r.read_var_u32().reinterpret_as_int()
  r.spend(nbytes)
  let view = r.read_view(nbytes)
  @pod.PodView::cast(view, 4, align=1) catch {
    _ => raise @wire.Refused::BadEncoding(at=r.offset(), got=nbytes)
  }
}

///|
/// Write a dense `Float64Array` directly in little-endian layout (zero boxing).
pub fn write_f64_array(w : @wire.Writer, values : ArrayView[Double]) -> Unit {
  let n = values.length()
  w.write_type_id(Float64Array)
  w.write_var_u32((n * 8).reinterpret_as_uint())
  for v in values {
    w.write_f64(v)
  }
}

///|
/// Read a dense `Float64Array` payload as a zero-copy `@pod.PodView`.
pub fn read_f64_pod(r : @wire.Reader) -> @pod.PodView raise {
  let nbytes = r.read_var_u32().reinterpret_as_int()
  r.spend(nbytes)
  let view = r.read_view(nbytes)
  @pod.PodView::cast(view, 8, align=1) catch {
    _ => raise @wire.Refused::BadEncoding(at=r.offset(), got=nbytes)
  }
}

///|
/// Write a dense `Int32Array` directly in little-endian layout (zero boxing).
pub fn write_i32_array(w : @wire.Writer, values : ArrayView[Int32]) -> Unit {
  let n = values.length()
  w.write_type_id(Int32Array)
  w.write_var_u32((n * 4).reinterpret_as_uint())
  for v in values {
    w.write_i32(v)
  }
}

///|
/// Read a dense `Int32Array` payload as a zero-copy `@pod.PodView`.
pub fn read_i32_pod(r : @wire.Reader) -> @pod.PodView raise {
  let nbytes = r.read_var_u32().reinterpret_as_int()
  r.spend(nbytes)
  let view = r.read_view(nbytes)
  @pod.PodView::cast(view, 4, align=1) catch {
    _ => raise @wire.Refused::BadEncoding(at=r.offset(), got=nbytes)
  }
}

///|
/// Write a dense `Int64Array` directly in little-endian layout (zero boxing).
pub fn write_i64_array(w : @wire.Writer, values : ArrayView[Int64]) -> Unit {
  let n = values.length()
  w.write_type_id(Int64Array)
  w.write_var_u32((n * 8).reinterpret_as_uint())
  for v in values {
    w.write_i64(v)
  }
}

///|
/// Write raw dense array bytes directly from a `@slice.MutByteSlice`.
pub fn write_raw_array(
  w : @wire.Writer,
  ty : @wire.TypeId,
  data : @slice.MutByteSlice,
) -> Unit raise {
  if !ty.is_dense() {
    raise @wire.Refused::BadType(at=w.length(), got=ty.code())
  }
  w.write_type_id(ty)
  let bytes = data.to_bytes()
  w.write_var_u32(bytes.length().reinterpret_as_uint())
  w.write_bytes(bytes)
}
