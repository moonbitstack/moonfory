// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn fixed_bytes(ty : RowType, v : RowValue) -> Array[Byte] {
  let buf = Buffer()
  match ty {
    Bool =>
      buf.write_byte(
        match v {
          Bool(x) => if x { 1 } else { 0 }
          _ => 0
        },
      )
    Int8 =>
      match v {
        Int8(x) => @fixed.write_i8(buf, x)
        _ => ()
      }
    Int16 =>
      match v {
        Int16(x) => @fixed.write_i16(buf, x, order=Little)
        _ => ()
      }
    Int32 =>
      match v {
        Int32(x) => @fixed.write_i32(buf, x, order=Little)
        _ => ()
      }
    Int64 =>
      match v {
        Int64(x) => @fixed.write_i64(buf, x, order=Little)
        _ => ()
      }
    Float32 =>
      match v {
        Float32(x) => @fixed.write_f32(buf, Float::from_double(x), order=Little)
        _ => ()
      }
    Float64 =>
      match v {
        Float64(x) => @fixed.write_f64(buf, x, order=Little)
        _ => ()
      }
    Timestamp =>
      match v {
        Timestamp(x) => @fixed.write_i64(buf, x, order=Little)
        _ => ()
      }
    Date =>
      match v {
        Date(x) => @fixed.write_i32(buf, x, order=Little)
        _ => ()
      }
    Duration =>
      match v {
        Duration(x) => @fixed.write_i64(buf, x, order=Little)
        _ => ()
      }
    _ => ()
  }
  buf.to_bytes().to_array()
}

///|
fn slot_of_fixed(ty : RowType, v : RowValue) -> Array[Byte] {
  let bytes = fixed_bytes(ty, v)
  let zero : Int32 = 0
  while bytes.length() < 8 {
    bytes.push(zero.to_byte())
  }
  bytes
}

///|
fn u64_to_8(v : UInt64) -> Array[Byte] {
  [
    (v & 0xffUL).to_byte(),
    ((v >> 8) & 0xffUL).to_byte(),
    ((v >> 16) & 0xffUL).to_byte(),
    ((v >> 24) & 0xffUL).to_byte(),
    ((v >> 32) & 0xffUL).to_byte(),
    ((v >> 40) & 0xffUL).to_byte(),
    ((v >> 48) & 0xffUL).to_byte(),
    ((v >> 56) & 0xffUL).to_byte(),
  ]
}

///|
fn pack(ty : RowType, v : RowValue, base : Int32) -> (Bytes, Int32) raise {
  match ty {
    String => {
      let raw = @utf8.encode(
        match v {
          String(s) => s
          _ => ""
        },
      )
      let buf = Buffer()
      buf.write_bytesview(raw)
      pad8(buf)
      (buf.to_bytes(), raw.length())
    }
    Binary => {
      let raw = match v {
        Binary(b) => b
        _ => Buffer().to_bytes()
      }
      let buf = Buffer()
      buf.write_bytesview(raw)
      pad8(buf)
      (buf.to_bytes(), raw.length())
    }
    Array(et) => {
      let arr = match v {
        Array(a) => a
        _ => []
      }
      let count = arr.length()
      let nulls = arr.map(fn(x) { x is Null })
      let head = Buffer()
      head.write_uint64_le(count.to_uint64())
      head.write_bytesview(null_bitmap(count, nulls))
      let elems = Buffer()
      let mut running = 0
      let bodies = Buffer()
      let width = row_width(et)
      let elem_region = count * width
      for j in 0..<count {
        match arr[j] {
          Null =>
            for _ in 0..<width {
              elems.write_byte(0)
            }
          _ =>
            if is_fixed(et) {
              for byte in fixed_bytes(et, arr[j]) {
                elems.write_byte(byte)
              }
            } else {
              let body_base = base +
                head.length() +
                align8(elem_region) +
                running
              let (body, logical) = pack(et, arr[j], body_base)
              let pair = (body_base.to_uint64() << 32) | logical.to_uint64()
              elems.write_uint64_le(pair)
              running = running + body.length()
              bodies.write_bytesview(body)
            }
        }
      }
      let block = Buffer()
      block.write_bytesview(head.to_bytes())
      block.write_bytesview(elems.to_bytes())
      pad8(block)
      block.write_bytesview(bodies.to_bytes())
      pad8(block)
      (block.to_bytes(), block.length())
    }
    Map(k, vv) => {
      let pairs = match v {
        Map(p) => p
        _ => []
      }
      let keys = pairs.map(fn(p) { p.0 })
      let vals = pairs.map(fn(p) { p.1 })
      let (keys_block, keys_size) = pack(
        Array(k),
        RowValue::Array(keys),
        base + 8,
      )
      let (vals_block, _) = pack(
        Array(vv),
        RowValue::Array(vals),
        base + 8 + keys_block.length(),
      )
      let block = Buffer()
      block.write_uint64_le(keys_size.to_uint64())
      block.write_bytesview(keys_block)
      block.write_bytesview(vals_block)
      pad8(block)
      (block.to_bytes(), block.length())
    }
    Struct(fs) => {
      let block = pack_row(
        fs,
        match v {
          Struct(vals) => vals.map(fn(x) { Some(x) })
          _ => []
        },
        base,
      )
      (block, block.length())
    }
    _ => (Buffer().to_bytes(), 0)
  }
}

///|
fn pack_row(
  fields : Array[RowField],
  values : Array[RowValue?],
  base : Int32,
) -> Bytes raise {
  let n = fields.length()
  let nbmp = (n + 63) / 64 * 8
  let fixed = nbmp + n * 8
  let bitmap : Array[Int32] = Array::make(nbmp, 0)
  let zero : Int32 = 0
  let zero8 : Array[Byte] = Array::make(8, zero.to_byte())
  let slots : Array[Array[Byte]] = Array::make(n, [])
  let var_buf = Buffer()
  for j in 0..<n {
    match values[j] {
      None => {
        bitmap[j / 8] = bitmap[j / 8] | (1 << (j % 8))
        slots[j] = zero8
      }
      Some(v) =>
        if v is RowValue::Null {
          bitmap[j / 8] = bitmap[j / 8] | (1 << (j % 8))
          slots[j] = zero8
        } else {
          let ty = fields[j].ty
          if is_fixed(ty) {
            slots[j] = slot_of_fixed(ty, v)
          } else {
            let vbase = fixed + var_buf.length()
            let (block, logical) = pack(ty, v, base + vbase)
            var_buf.write_bytesview(block)
            let pair = ((base + vbase).to_uint64() << 32) | logical.to_uint64()
            slots[j] = u64_to_8(pair)
          }
        }
    }
  }
  let out = Buffer()
  for b in bitmap {
    out.write_byte(b.to_byte())
  }
  for s in slots {
    for byte in s {
      out.write_byte(byte)
    }
  }
  out.write_bytesview(var_buf.to_bytes())
  out.to_bytes()
}

///|
/// A builder for one row.
pub(all) struct Row {
  schema : RowSchema
  values : Array[RowValue?]
}

///|
/// Start a row against `schema`. Every field begins null until `set`.
pub fn Row::new(schema : RowSchema) -> Row {
  { schema, values: Array::make(schema.fields.length(), None), }
}

///|
/// Place `v` in field `i`.
pub fn Row::set(self : Row, i : Int32, v : RowValue) -> Unit raise {
  let field = self.schema.fields[i]
  if v is RowValue::Null || fits(field.ty, v) {
    self.values[i] = Some(v)
  } else {
    raise @wire.Refused::BadType(at=i, got=0)
  }
}

///|
/// Serialise the row into bytes.
pub fn Row::finish(self : Row) -> Bytes raise {
  pack_row(self.schema.fields, self.values, 0)
}
