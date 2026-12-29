// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A self-describing xlang dynamic value.
#derive(Eq, Debug)
pub(all) enum Value {
  Null
  Bool(Bool)
  Int(Int64)
  UInt(UInt64)
  Float(Double)
  Str(String)
  Binary(Bytes)
  List(@wire.TypeId, Array[Value])
  Map(Array[(Value, Value)])
  Struct(@meta.StructMeta, Array[(String, Value)])
  Enum(Int32, Int32)
  Timestamp(Int64, Int32)
  Date(Int64)
  Duration(Int64, Int32)
  Decimal(Int32, @bigint.BigInt)
  Shared(Int32, Value)
  Pointer(Int32)
}

///|
/// Look up a struct field by name (also accessible via `val["name"]`).
#alias("_[_]")
pub fn Value::at(self : Value, name : String) -> Value {
  match self {
    Struct(_, fields) => lookup(fields, name)
    Shared(_, inner) => inner.at(name)
    _ => Null
  }
}

///|
pub impl Show for Value with fn output(self, logger) {
  match self {
    Null => logger.write_string("Null")
    Bool(b) => logger.write_string("Bool(\{b})")
    Int(i) => logger.write_string("Int(\{i})")
    UInt(u) => logger.write_string("UInt(\{u})")
    Float(d) => logger.write_string("Float(\{d})")
    Str(s) => logger.write_string("Str(\"" + s + "\")")
    Binary(b) => logger.write_string("Binary(" + @base16.encode(b) + ")")
    List(kind, items) => {
      logger.write_string("List(" + kind.to_string() + ", [")
      for i in 0..<items.length() {
        if i > 0 {
          logger.write_string(", ")
        }
        logger.write_string(items[i].to_string())
      }
      logger.write_string("])")
    }
    Map(entries) => {
      logger.write_string("Map([")
      for i in 0..<entries.length() {
        let (k, v) = entries[i]
        if i > 0 {
          logger.write_string(", ")
        }
        logger.write_string("(" + k.to_string() + ", " + v.to_string() + ")")
      }
      logger.write_string("])")
    }
    Struct(meta, fields) => {
      logger.write_string("Struct(\{meta.user()}, [")
      for i in 0..<fields.length() {
        let (name, v) = fields[i]
        if i > 0 {
          logger.write_string(", ")
        }
        logger.write_string(name + ": " + v.to_string())
      }
      logger.write_string("])")
    }
    Enum(user, ordinal) => logger.write_string("Enum(\{user}, \{ordinal})")
    Timestamp(seconds, nanos) =>
      logger.write_string("Timestamp(\{seconds}, \{nanos})")
    Date(days) => logger.write_string("Date(\{days})")
    Duration(seconds, nanos) =>
      logger.write_string("Duration(\{seconds}, \{nanos})")
    Decimal(scale, unscaled) =>
      logger.write_string("Decimal(\{scale}, \{unscaled})")
    Shared(key, v) =>
      logger.write_string("Shared(\{key}, " + v.to_string() + ")")
    Pointer(key) => logger.write_string("Pointer(\{key})")
  }
}

///|
pub extend Value with Debug::{to_repr}

///|
pub extend Value with Show::{to_string, output}

///|
pub extend Value with Eq::{not_equal, equal}

///|
/// The wire type ID this value goes out as.
pub fn Value::ty(self : Value) -> @wire.TypeId {
  match self {
    Null => NoneType
    Bool(_) => Bool
    Int(_) => Int64
    UInt(_) => UInt64
    Float(_) => Float64
    Str(_) => String
    Binary(_) => Binary
    List(kind, _) => kind
    Map(_) => Map
    Struct(_, _) => Struct
    Enum(_, _) => Enum
    Timestamp(_, _) => Timestamp
    Date(_) => Date
    Duration(_, _) => Duration
    Decimal(_, _) => Decimal
    Shared(_, inner) => inner.ty()
    Pointer(_) => Unknown
  }
}

///|
pub impl Codec for Value with fn ty(self) -> @wire.TypeId {
  self.ty()
}

///|
pub impl Codec for Value with fn write_data(self, w : @wire.Writer) -> Unit raise {
  write_value_data(w, self)
}

///|
pub impl Codec for Value with fn read_data(r : @wire.Reader, ty : @wire.TypeId) -> Value raise {
  read_body(r, ty)
}

///|
pub extend Value with Codec::{write_data, read_data}

///|
/// Write a value: type ID followed by its body.
pub fn write_value(w : @wire.Writer, v : Value) -> Unit raise {
  w.write_type_id(v.ty())
  write_value_data(w, v)
}

///|
/// Write everything after the type ID.
pub fn write_value_data(w : @wire.Writer, v : Value) -> Unit raise {
  match v {
    Struct(meta, _) => w.write_var_u32(meta.user().reinterpret_as_uint())
    Enum(user, _) => w.write_var_u32(user.reinterpret_as_uint())
    _ => ()
  }
  write_body(w, v)
}

///|
/// Read a value: type ID followed by its body.
pub fn read_value(r : @wire.Reader) -> Value raise {
  read_body(r, r.read_type_id())
}

///|
/// Write the body of a value whose type ID is already on the wire.
pub fn write_body(w : @wire.Writer, v : Value) -> Unit raise {
  match v {
    Null => ()
    Bool(b) => w.write_bool(b)
    Int(i) => w.write_i64(i)
    UInt(u) => w.write_u64(u)
    Float(d) => w.write_f64(d)
    Str(s) => w.write_string(s)
    Binary(b) => w.write_binary(b)
    List(kind, items) =>
      if kind.is_dense() {
        write_dense(w, kind, items)
      } else {
        write_list_body(w, items)
      }
    Map(entries) => write_map_body(w, entries)
    Struct(meta, fields) => write_struct_body(w, meta, fields)
    Enum(_, ordinal) => w.write_var_u32(ordinal.reinterpret_as_uint())
    Timestamp(seconds, nanos) => {
      w.write_i64(seconds)
      w.write_u32(nanos.reinterpret_as_uint())
    }
    Date(days) => w.write_var_i64(days)
    Duration(seconds, nanos) => {
      w.write_var_i64(seconds)
      w.write_i32(nanos)
    }
    Decimal(scale, unscaled) => write_decimal(w, scale, unscaled)
    Shared(_, inner) => write_body(w, inner)
    Pointer(key) =>
      raise @wire.Refused::Unsupported(kind="pointer \{key} outside a slot")
  }
}

///|
/// Read the body of a value whose type ID is already known.
pub fn read_body(r : @wire.Reader, ty : @wire.TypeId) -> Value raise {
  match ty {
    NoneType => Null
    Bool => Bool(r.read_bool())
    Int8 => Int(r.read_i8().to_int64())
    Int16 => Int(r.read_i16().to_int64())
    Int32 => Int(r.read_i32().to_int64())
    VarInt32 => Int(r.read_var_i32().to_int64())
    Int64 => Int(r.read_i64())
    VarInt64 => Int(r.read_var_i64())
    TaggedInt64 => Int(r.read_tagged_i64())
    UInt8 => UInt(r.read_u8().reinterpret_as_uint().to_uint64())
    UInt16 => UInt(r.read_u16().reinterpret_as_uint().to_uint64())
    UInt32 => UInt(r.read_u32().to_uint64())
    VarUInt32 => UInt(r.read_var_u32().to_uint64())
    UInt64 => UInt(r.read_u64())
    VarUInt64 => UInt(r.read_var_u64())
    TaggedUInt64 => UInt(r.read_tagged_u64())
    Float16 => Float(half(r.read_u16()))
    BFloat16 => Float(bfloat(r.read_u16()))
    Float32 => Float(r.read_f32().to_double())
    Float64 => Float(r.read_f64())
    String => Str(r.read_string())
    Binary => Binary(r.read_binary())
    List => read_list_body(r, List)
    Set => read_list_body(r, Set)
    Map => read_map_body(r)
    Timestamp => {
      let seconds = r.read_i64()
      Timestamp(seconds, r.read_u32().reinterpret_as_int())
    }
    Date => Date(r.read_var_i64())
    Duration => {
      let seconds = r.read_var_i64()
      Duration(seconds, r.read_i32())
    }
    Decimal => read_decimal(r)
    Struct => read_struct_body(r)
    Enum => {
      let user = r.read_var_u32().reinterpret_as_int()
      Enum(user, r.read_var_u32().reinterpret_as_int())
    }
    NamedEnum | CompatibleStruct | NamedStruct | NamedCompatibleStruct =>
      raise @wire.Refused::Unsupported(kind="type \{ty.code()}")
    Float8 => raise @wire.Refused::Unsupported(kind="float8")
    Array => raise @wire.Refused::Unsupported(kind="array")
    _ =>
      if ty.is_dense() {
        read_dense(r, ty)
      } else {
        raise @wire.Refused::Unsupported(kind="type \{ty.code()}")
      }
  }
}
