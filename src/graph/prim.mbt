// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub impl Codec for Bool with fn ty(_self) -> @wire.TypeId {
  Bool
}

///|
pub impl Codec for Bool with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_bool(self)
}

///|
pub impl Codec for Bool with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Bool raise {
  if ty != Bool {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::Bool.code(),
      got=ty.code(),
    )
  }
  r.read_bool()
}

///|
pub impl Codec for Int32 with fn ty(_self) -> @wire.TypeId {
  Int32
}

///|
pub impl Codec for Int32 with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_i32(self)
}

///|
pub impl Codec for Int32 with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Int32 raise {
  narrow(r, signed(r, ty))
}

///|
pub impl Codec for Int64 with fn ty(_self) -> @wire.TypeId {
  Int64
}

///|
pub impl Codec for Int64 with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_i64(self)
}

///|
pub impl Codec for Int64 with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Int64 raise {
  signed(r, ty)
}

///|
pub impl Codec for UInt32 with fn ty(_self) -> @wire.TypeId {
  UInt32
}

///|
pub impl Codec for UInt32 with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_u32(self)
}

///|
pub impl Codec for UInt32 with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> UInt32 raise {
  let v = unsigned(r, ty)
  if v > 4_294_967_295UL {
    raise @wire.Refused::TooLarge(
      at=r.offset(),
      limit=4_294_967_295L,
      got=v.reinterpret_as_int64(),
    )
  }
  v.to_uint()
}

///|
pub impl Codec for UInt64 with fn ty(_self) -> @wire.TypeId {
  UInt64
}

///|
pub impl Codec for UInt64 with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_u64(self)
}

///|
pub impl Codec for UInt64 with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> UInt64 raise {
  unsigned(r, ty)
}

///|
pub impl Codec for Byte with fn ty(_self) -> @wire.TypeId {
  UInt8
}

///|
pub impl Codec for Byte with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_u8(self.to_int())
}

///|
pub impl Codec for Byte with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Byte raise {
  let v = unsigned(r, ty)
  if v > 255UL {
    raise @wire.Refused::TooLarge(
      at=r.offset(),
      limit=255L,
      got=v.reinterpret_as_int64(),
    )
  }
  v.to_int().to_byte()
}

///|
pub impl Codec for Float with fn ty(_self) -> @wire.TypeId {
  Float32
}

///|
pub impl Codec for Float with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_f32(self)
}

///|
pub impl Codec for Float with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Float raise {
  Float::from_double(numbers(r, ty))
}

///|
pub impl Codec for Double with fn ty(_self) -> @wire.TypeId {
  Float64
}

///|
pub impl Codec for Double with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_f64(self)
}

///|
pub impl Codec for Double with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Double raise {
  numbers(r, ty)
}

///|
pub impl Codec for String with fn ty(_self) -> @wire.TypeId {
  String
}

///|
pub impl Codec for String with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_string(self)
}

///|
pub impl Codec for String with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> String raise {
  if ty != String {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::String.code(),
      got=ty.code(),
    )
  }
  r.read_string()
}

///|
pub impl Codec for Bytes with fn ty(_self) -> @wire.TypeId {
  Binary
}

///|
pub impl Codec for Bytes with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_binary(self)
}

///|
pub impl Codec for Bytes with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Bytes raise {
  if ty != Binary {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::Binary.code(),
      got=ty.code(),
    )
  }
  r.read_binary()
}

///|
pub impl Codec for @bigint.BigInt with fn ty(_self) -> @wire.TypeId {
  Decimal
}

///|
pub impl Codec for @bigint.BigInt with fn write_data(self, w : @wire.Writer) -> Unit raise {
  write_decimal(w, 0, self)
}

///|
pub impl Codec for @bigint.BigInt with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> @bigint.BigInt raise {
  if ty != Decimal {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::Decimal.code(),
      got=ty.code(),
    )
  }
  match read_decimal(r) {
    Decimal(_, unscaled) => unscaled
    _ =>
      raise @wire.Refused::WantType(
        at=r.offset(),
        want=@wire.TypeId::Decimal.code(),
        got=ty.code(),
      )
  }
}

///|
pub impl Codec for @moonuuid.Uuid with fn ty(_self) -> @wire.TypeId {
  Binary
}

///|
pub impl Codec for @moonuuid.Uuid with fn write_data(self, w : @wire.Writer) -> Unit raise {
  w.write_binary(self.bytes())
}

///|
pub impl Codec for @moonuuid.Uuid with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> @moonuuid.Uuid raise {
  if ty != Binary {
    raise @wire.Refused::WantType(
      at=r.offset(),
      want=@wire.TypeId::Binary.code(),
      got=ty.code(),
    )
  }
  let raw = r.read_binary()
  @moonuuid.Uuid::of_bytes(raw[:]) catch {
    _ => raise @wire.Refused::BadEncoding(at=r.offset(), got=raw.length())
  }
}

///|
fn signed(r : @wire.Reader, ty : @wire.TypeId) -> Int64 raise {
  match ty {
    Int8 => r.read_i8().to_int64()
    Int16 => r.read_i16().to_int64()
    Int32 => r.read_i32().to_int64()
    VarInt32 => r.read_var_i32().to_int64()
    Int64 => r.read_i64()
    VarInt64 => r.read_var_i64()
    TaggedInt64 => r.read_tagged_i64()
    _ =>
      raise @wire.Refused::WantType(
        at=r.offset(),
        want=@wire.TypeId::Int32.code(),
        got=ty.code(),
      )
  }
}

///|
fn unsigned(r : @wire.Reader, ty : @wire.TypeId) -> UInt64 raise {
  match ty {
    UInt8 => r.read_u8().reinterpret_as_uint().to_uint64()
    UInt16 => r.read_u16().reinterpret_as_uint().to_uint64()
    UInt32 => r.read_u32().to_uint64()
    VarUInt32 => r.read_var_u32().to_uint64()
    UInt64 => r.read_u64()
    VarUInt64 => r.read_var_u64()
    TaggedUInt64 => r.read_tagged_u64()
    _ =>
      raise @wire.Refused::WantType(
        at=r.offset(),
        want=@wire.TypeId::UInt64.code(),
        got=ty.code(),
      )
  }
}

///|
fn numbers(r : @wire.Reader, ty : @wire.TypeId) -> Double raise {
  match ty {
    Float16 => half(r.read_u16())
    BFloat16 => bfloat(r.read_u16())
    Float32 => r.read_f32().to_double()
    Float64 => r.read_f64()
    _ =>
      raise @wire.Refused::WantType(
        at=r.offset(),
        want=@wire.TypeId::Float64.code(),
        got=ty.code(),
      )
  }
}

///|
fn narrow(r : @wire.Reader, v : Int64) -> Int32 raise {
  if v < -2_147_483_648L || v > 2_147_483_647L {
    raise @wire.Refused::TooLarge(at=r.offset(), limit=2_147_483_647L, got=v)
  }
  v.to_int()
}
