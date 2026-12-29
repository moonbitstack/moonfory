// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn write_list_body(w : @wire.Writer, items : Array[Value]) -> Unit raise {
  w.write_var_u32(items.length().reinterpret_as_uint())
  if items.length() == 0 {
    return
  }
  let mut has_null = false
  let mut same = true
  let mut first : @wire.TypeId? = None
  for item in items {
    if item is Null {
      has_null = true
    } else {
      let ty = item.ty()
      match first {
        None => first = Some(ty)
        Some(t) => if t != ty { same = false }
      }
    }
  }
  let mut header = 0
  if has_null {
    header = header | 0x02
  }
  if same && first is Some(_) {
    header = header | 0x08
  }
  w.write_byte(header)
  if same {
    match first {
      Some(t) => w.write_type_id(t)
      None => ()
    }
  }
  for item in items {
    if has_null {
      if item is Null {
        w.write_byte(0xFD)
        continue
      }
      w.write_byte(0xFF)
    }
    if same {
      write_value_data(w, item)
    } else {
      write_value(w, item)
    }
  }
}

///|
fn read_list_body(r : @wire.Reader, kind : @wire.TypeId) -> Value raise {
  read_list_into(r, kind, [], None)
}

///|
fn read_list_into(
  r : @wire.Reader,
  kind : @wire.TypeId,
  items : Array[Value],
  declared : @wire.TypeId?,
) -> Value raise {
  let n = r.read_var_u32().reinterpret_as_int()
  r.spend(n)
  if n == 0 {
    return List(kind, items)
  }
  r.enter()
  let at = r.offset()
  let header = r.read_byte()
  let has_null = (header & 0x02) != 0
  let same = (header & 0x08) != 0
  let element : @wire.TypeId? = if (header & 0x04) != 0 {
    match declared {
      Some(ty) => Some(ty)
      None =>
        raise @wire.Refused::Unsupported(kind="list of an undeclared type")
    }
  } else if same {
    Some(r.read_type_id())
  } else {
    None
  }
  for _ in 0..<n {
    if has_null {
      let flag = r.read_i8()
      if flag == -3 {
        items.push(Null)
        continue
      }
      if flag != -1 {
        raise @wire.Refused::BadEncoding(at=r.offset() - 1, got=flag)
      }
    }
    match element {
      Some(ty) => items.push(read_body(r, ty))
      None => items.push(read_value(r))
    }
  }
  if items.length() != n {
    raise @wire.Refused::Truncated(at~, want=n, got=items.length())
  }
  r.leave()
  List(kind, items)
}

///|
fn write_map_body(
  w : @wire.Writer,
  entries : Array[(Value, Value)],
) -> Unit raise {
  w.write_var_u32(entries.length().reinterpret_as_uint())
  let mut chunk : Array[(Value, Value)] = []
  let mut key_ty : @wire.TypeId? = None
  let mut val_ty : @wire.TypeId? = None
  for (k, v) in entries {
    if k is Null || v is Null {
      write_map_chunk(w, chunk, key_ty, val_ty)
      chunk = []
      key_ty = None
      val_ty = None
      write_null_pair(w, k, v)
      continue
    }
    let kt = k.ty()
    let vt = v.ty()
    let fits = match (key_ty, val_ty) {
      (Some(a), Some(b)) => a == kt && b == vt
      _ => true
    }
    if !fits || chunk.length() >= 255 {
      write_map_chunk(w, chunk, key_ty, val_ty)
      chunk = []
      key_ty = None
      val_ty = None
    }
    key_ty = Some(kt)
    val_ty = Some(vt)
    chunk.push((k, v))
  }
  write_map_chunk(w, chunk, key_ty, val_ty)
}

///|
fn write_map_chunk(
  w : @wire.Writer,
  chunk : Array[(Value, Value)],
  key_ty : @wire.TypeId?,
  val_ty : @wire.TypeId?,
) -> Unit raise {
  if chunk.length() == 0 {
    return
  }
  w.write_byte(0x00)
  w.write_byte(chunk.length())
  match key_ty {
    Some(t) => w.write_type_id(t)
    None => ()
  }
  match val_ty {
    Some(t) => w.write_type_id(t)
    None => ()
  }
  for (k, v) in chunk {
    write_value_data(w, k)
    write_value_data(w, v)
  }
}

///|
fn write_null_pair(w : @wire.Writer, k : Value, v : Value) -> Unit raise {
  if k is Null && v is Null {
    w.write_byte(0x12)
  } else if v is Null {
    w.write_byte(0x10)
    write_value(w, k)
  } else {
    w.write_byte(0x02)
    write_value(w, v)
  }
}

///|
fn read_map_body(r : @wire.Reader) -> Value raise {
  read_map_into(r, [])
}

///|
fn read_map_into(
  r : @wire.Reader,
  entries : Array[(Value, Value)],
) -> Value raise {
  let total = r.read_var_u32().reinterpret_as_int()
  r.spend(total)
  r.enter()
  while entries.length() < total {
    let at = r.offset()
    let header = r.read_byte()
    let key_null = (header & 0x02) != 0
    let val_null = (header & 0x10) != 0
    if key_null && val_null {
      entries.push((Null, Null))
      continue
    }
    if key_null || val_null {
      let key = if key_null {
        Value::Null
      } else if (header & 0x04) != 0 {
        raise @wire.Refused::Unsupported(kind="map key of a declared type")
      } else {
        read_value(r)
      }
      let value = if val_null {
        Value::Null
      } else if (header & 0x20) != 0 {
        raise @wire.Refused::Unsupported(kind="map value of a declared type")
      } else {
        read_value(r)
      }
      entries.push((key, value))
      continue
    }
    let size = r.read_byte()
    if size == 0 {
      raise @wire.Refused::BadEncoding(at~, got=size)
    }
    if (header & 0x04) != 0 || (header & 0x20) != 0 {
      raise @wire.Refused::Unsupported(kind="map of a declared type")
    }
    let key_ty = r.read_type_id()
    let val_ty = r.read_type_id()
    for _ in 0..<size {
      entries.push((read_body(r, key_ty), read_body(r, val_ty)))
    }
  }
  r.leave()
  Map(entries)
}
