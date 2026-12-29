// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
let active_schemas : Map[Int32, @meta.StructMeta] = Map([])

///|
let active_nodes : Map[Int32, Value] = Map([])

///|
fn set_active_schemas(schemas : Array[@meta.StructMeta]) -> Unit {
  active_schemas.clear()
  active_nodes.clear()
  for m in schemas {
    active_schemas.set(m.user(), m)
  }
}

///|
fn ref_key(id : Int32) -> Int32 {
  if id == 0 {
    @wire.root_key
  } else {
    id
  }
}

///|
fn lookup(fields : Array[(String, Value)], name : String) -> Value {
  for (k, v) in fields {
    if k == name {
      return v
    }
  }
  Null
}

///|
fn read_struct_body(r : @wire.Reader) -> Value raise {
  let user = r.read_var_u32().reinterpret_as_int()
  let meta = match active_schemas.get(user) {
    Some(m) => m
    None => raise @wire.Refused::Unsupported(kind="struct \{user}")
  }
  let _ = r.read_i32()
  Struct(meta, read_fields_into(r, meta, []))
}

///|
fn declared_order(
  meta : @meta.StructMeta,
  fields : Array[(String, Value)],
) -> Unit {
  if fields.length() < 2 {
    return
  }
  let declared : Array[(String, Value)] = []
  for field in meta.fields() {
    for pair in fields {
      if pair.0 == field.name() {
        declared.push(pair)
        break
      }
    }
  }
  if declared.length() != fields.length() {
    return
  }
  for i in 0..<fields.length() {
    fields[i] = declared[i]
  }
}

///|
fn write_body_as(w : @wire.Writer, ty : @wire.TypeId, v : Value) -> Unit raise {
  match (ty, v) {
    (Bool, Bool(b)) => w.write_bool(b)
    (Int8, Int(i)) => w.write_i8(i.to_int())
    (Int16, Int(i)) => w.write_i16(i.to_int())
    (Int32, Int(i)) => w.write_i32(i.to_int())
    (VarInt32, Int(i)) => w.write_var_i32(i.to_int())
    (Int64, Int(i)) => w.write_i64(i)
    (VarInt64, Int(i)) => w.write_var_i64(i)
    (TaggedInt64, Int(i)) => w.write_tagged_i64(i)
    (UInt8, UInt(u)) => w.write_u8(u.reinterpret_as_int64().to_int())
    (UInt16, UInt(u)) => w.write_u16(u.reinterpret_as_int64().to_int())
    (UInt32, UInt(u)) => w.write_u32(u.to_uint())
    (VarUInt32, UInt(u)) => w.write_var_u32(u.to_uint())
    (UInt64, UInt(u)) => w.write_u64(u)
    (VarUInt64, UInt(u)) => w.write_var_u64(u)
    (TaggedUInt64, UInt(u)) => w.write_tagged_u64(u)
    (Float32, Float(d)) => w.write_f32(Float::from_double(d))
    (Float64, Float(d)) => w.write_f64(d)
    (String, Str(s)) => w.write_string(s)
    (Binary, Binary(b)) => w.write_binary(b)
    (_, _) =>
      if ty == v.ty() {
        write_value_data(w, v)
      } else {
        raise @wire.Refused::WantType(
          at=w.length(),
          want=ty.code(),
          got=v.ty().code(),
        )
      }
  }
}

///|
fn write_struct_body(
  w : @wire.Writer,
  meta : @meta.StructMeta,
  fields : Array[(String, Value)],
) -> Unit raise {
  w.write_i32(meta.hash())
  write_struct_body_of(w, meta, fields)
}

///|
fn write_struct_body_of(
  w : @wire.Writer,
  meta : @meta.StructMeta,
  fields : Array[(String, Value)],
) -> Unit raise {
  for field in meta.ordered() {
    let given = lookup(fields, field.name())
    let mut value = given
    if field.track_ref {
      match given {
        Null => {
          w.write_byte(0xFD)
          continue
        }
        Pointer(key) => {
          if !w.write_ref(ref_key(key)) {
            raise @wire.Refused::BadRef(at=w.length(), got=key)
          }
          continue
        }
        Shared(key, inner) => {
          if !w.write_tracked(ref_key(key)) {
            continue
          }
          value = inner
        }
        _ => w.write_fresh()
      }
    } else if field.nullable() {
      if given is Null {
        w.write_byte(0xFD)
        continue
      }
      w.write_byte(0xFF)
    }
    match field.child {
      Some(child) => {
        let inner = match value {
          Struct(_, fs) => fs
          Shared(_, Struct(_, fs)) => fs
          _ =>
            raise @wire.Refused::WantType(
              at=w.length(),
              want=field.ty.code(),
              got=value.ty().code(),
            )
        }
        w.write_i32(child.hash())
        write_struct_body_of(w, child, inner)
        continue
      }
      None => if field.ty.is_user() { w.write_type_id(field.ty) }
    }
    write_body_as(w, field.ty, value)
  }
}

///|
fn read_fields_into(
  r : @wire.Reader,
  meta : @meta.StructMeta,
  out : Array[(String, Value)],
) -> Array[(String, Value)] raise {
  if meta.fields().length() > r.config.fields {
    raise @wire.Refused::TooLarge(
      at=r.offset(),
      limit=r.config.fields.to_int64(),
      got=meta.fields().length().to_int64(),
    )
  }
  r.enter()
  for field in meta.ordered() {
    let mut tracked : Int32? = None
    if field.nullable() || field.track_ref {
      match r.read_ref_flag() {
        Null => {
          out.push((field.name(), Null))
          continue
        }
        Ref(id~) => {
          let value = if field.track_ref {
            Pointer(id)
          } else {
            resolve_ref(r, id)
          }
          out.push((field.name(), value))
          continue
        }
        NotNull => ()
        RefValue(id~) => tracked = Some(id)
      }
    }
    match field.child {
      Some(child) => {
        let _ = r.read_i32()
        let fields : Array[(String, Value)] = []
        match tracked {
          Some(id) => active_nodes.set(id, Struct(child, fields))
          None => ()
        }
        let _ = read_fields_into(r, child, fields)
        let value = match tracked {
          Some(id) if field.track_ref => Shared(id, Struct(child, fields))
          _ => Struct(child, fields)
        }
        out.push((field.name(), value))
        continue
      }
      None => ()
    }
    if field.ty.is_user() {
      let (got, user) = r.read_user_type()
      if got != field.ty {
        raise @wire.Refused::WantType(
          at=r.offset(),
          want=field.ty.code(),
          got=got.code(),
        )
      }
      if got == Enum || got == NamedEnum {
        out.push(
          (field.name(), Enum(user, r.read_var_u32().reinterpret_as_int())),
        )
        continue
      }
      let child = match active_schemas.get(user) {
        Some(m) => m
        None => raise @wire.Refused::Unsupported(kind="struct \{user}")
      }
      let _ = r.read_i32()
      let fields : Array[(String, Value)] = []
      match tracked {
        Some(id) => active_nodes.set(id, Struct(child, fields))
        None => ()
      }
      let _ = read_fields_into(r, child, fields)
      let value = match tracked {
        Some(id) if field.track_ref => Shared(id, Struct(child, fields))
        _ => Struct(child, fields)
      }
      out.push((field.name(), value))
      continue
    }
    let value = match tracked {
      Some(id) if field.ty == List || field.ty == Set => {
        let items : Array[Value] = []
        active_nodes.set(id, List(field.ty, items))
        read_list_into(r, field.ty, items, field.element)
      }
      Some(id) if field.ty == Map => {
        let entries : Array[(Value, Value)] = []
        active_nodes.set(id, Map(entries))
        read_map_into(r, entries)
      }
      _ =>
        if field.ty == List || field.ty == Set {
          read_list_into(r, field.ty, [], field.element)
        } else {
          read_body(r, field.ty)
        }
    }
    let value = match tracked {
      Some(id) if field.track_ref => Shared(id, value)
      _ => value
    }
    out.push((field.name(), value))
  }
  declared_order(meta, out)
  r.leave()
  out
}

///|
fn resolve_ref(r : @wire.Reader, id : Int32) -> Value raise {
  match active_nodes.get(id) {
    Some(v) => v
    None => {
      let saved = r.enter_ref(id)
      let v = read_value(r)
      r.leave_ref(saved)
      v
    }
  }
}
