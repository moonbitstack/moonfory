// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub impl[T : Codec] Codec for Array[T] with fn ty(_self) -> @wire.TypeId {
  List
}

///|
pub impl[T : Codec] Codec for Array[T] with fn write_data(
  self : Array[T],
  w : @wire.Writer,
) -> Unit raise {
  w.write_var_u32(self.length().reinterpret_as_uint())
  if self.length() == 0 {
    return
  }
  w.write_byte(0x08)
  w.write_type_id(self[0].ty())
  for item in self {
    item.write_data(w)
  }
}

///|
pub impl[T : Codec] Codec for Array[T] with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> Array[T] raise {
  if ty != List && ty != Set {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::List.code(),
      got=ty.code(),
    )
  }
  let n = r.read_var_u32().reinterpret_as_int()
  r.spend(n)
  let out : Array[T] = []
  if n == 0 {
    return out
  }
  let header = r.read_byte()
  if (header & 0x02) != 0 {
    raise @wire.Refused::Unsupported(kind="list with null elements")
  }
  if (header & 0x04) != 0 {
    raise @wire.Refused::Unsupported(kind="list of a declared type")
  }
  if (header & 0x08) != 0 {
    let element = r.read_type_id()
    for _ in 0..<n {
      out.push(T::read_data(r, element))
    }
  } else {
    for _ in 0..<n {
      let element = r.read_type_id()
      out.push(T::read_data(r, element))
    }
  }
  out
}

///|
pub impl[T : Codec] Codec for FixedArray[T] with fn ty(_self) -> @wire.TypeId {
  List
}

///|
pub impl[T : Codec] Codec for FixedArray[T] with fn write_data(
  self : FixedArray[T],
  w : @wire.Writer,
) -> Unit raise {
  w.write_var_u32(self.length().reinterpret_as_uint())
  if self.length() == 0 {
    return
  }
  w.write_byte(0x08)
  w.write_type_id(self[0].ty())
  for item in self {
    item.write_data(w)
  }
}

///|
pub impl[T : Codec] Codec for FixedArray[T] with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> FixedArray[T] raise {
  let arr : Array[T] = Codec::read_data(r, ty)
  FixedArray::from_array(arr)
}

///|
pub impl[T : Codec] Codec for T? with fn ty(self : T?) -> @wire.TypeId {
  match self {
    Some(v) => v.ty()
    None => NoneType
  }
}

///|
pub impl[T : Codec] Codec for T? with fn write_data(self : T?, w : @wire.Writer) -> Unit raise {
  match self {
    None => w.write_byte(0xFD)
    Some(v) => {
      w.write_byte(0xFF)
      w.write_type_id(v.ty())
      v.write_data(w)
    }
  }
}

///|
pub impl[T : Codec] Codec for T? with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> T? raise {
  if ty == NoneType {
    return None
  }
  let flag = r.read_i8()
  if flag == -3 {
    None
  } else if flag == -1 || flag == 0 {
    let elem_ty = r.read_type_id()
    Some(T::read_data(r, elem_ty))
  } else {
    raise @wire.Refused::BadEncoding(at=r.offset() - 1, got=flag)
  }
}

///|
pub impl[T : Codec + Hash + Eq] Codec for Set[T] with fn ty(_self : Set[T]) -> @wire.TypeId {
  Set
}

///|
pub impl[T : Codec + Hash + Eq] Codec for Set[T] with fn write_data(
  self : Set[T],
  w : @wire.Writer,
) -> Unit raise {
  let items = self.to_array()
  w.write_var_u32(items.length().reinterpret_as_uint())
  if items.length() == 0 {
    return
  }
  w.write_byte(0x08)
  w.write_type_id(Codec::ty(items[0]))
  for item in items {
    Codec::write_data(item, w)
  }
}

///|
pub impl[T : Codec + Hash + Eq] Codec for Set[T] with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> Set[T] raise {
  let items : Array[T] = Codec::read_data(r, ty)
  Set::from_array(items)
}

///|
pub impl[K : Codec + Hash + Eq, V : Codec] Codec for Map[K, V] with fn ty(
  _self : Map[K, V],
) -> @wire.TypeId {
  Map
}

///|
pub impl[K : Codec + Hash + Eq, V : Codec] Codec for Map[K, V] with fn write_data(
  self : Map[K, V],
  w : @wire.Writer,
) -> Unit raise {
  let pairs : Array[(K, V)] = []
  for pair in self.iter() {
    pairs.push(pair)
  }
  w.write_var_u32(pairs.length().reinterpret_as_uint())
  let mut at = 0
  while at < pairs.length() {
    let size = if pairs.length() - at > 255 { 255 } else { pairs.length() - at }
    let (_, value) = pairs[at]
    w.write_byte(0x00)
    w.write_byte(size)
    w.write_type_id(Codec::ty(pairs[at].0))
    w.write_type_id(value.ty())
    for i in at..<(at + size) {
      let (k, v) = pairs[i]
      Codec::write_data(k, w)
      Codec::write_data(v, w)
    }
    at = at + size
  }
}

///|
pub impl[K : Codec + Hash + Eq, V : Codec] Codec for Map[K, V] with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> Map[K, V] raise {
  if ty != Map {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::Map.code(),
      got=ty.code(),
    )
  }
  let total = r.read_var_u32().reinterpret_as_int()
  r.spend(total)
  let out : Map[K, V] = Map([])
  while out.length() < total {
    let header = r.read_byte()
    if (header & 0x02) != 0 || (header & 0x10) != 0 {
      raise @wire.Refused::Unsupported(kind="map with a null key or value")
    }
    if (header & 0x04) != 0 || (header & 0x20) != 0 {
      raise @wire.Refused::Unsupported(kind="map of a declared type")
    }
    let size = r.read_byte()
    let key_ty = r.read_type_id()
    let val_ty = r.read_type_id()
    for _ in 0..<size {
      out.set(Codec::read_data(r, key_ty), Codec::read_data(r, val_ty))
    }
  }
  out
}
