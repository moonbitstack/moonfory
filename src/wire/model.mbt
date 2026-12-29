// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Every type ID, by the name it is written under in a `Raw` description.
let names : Array[(String, TypeId)] = [
  ("unknown", Unknown),
  ("bool", Bool),
  ("int8", Int8),
  ("int16", Int16),
  ("int32", Int32),
  ("var_int32", VarInt32),
  ("int64", Int64),
  ("var_int64", VarInt64),
  ("tagged_int64", TaggedInt64),
  ("uint8", UInt8),
  ("uint16", UInt16),
  ("uint32", UInt32),
  ("var_uint32", VarUInt32),
  ("uint64", UInt64),
  ("var_uint64", VarUInt64),
  ("tagged_uint64", TaggedUInt64),
  ("float8", Float8),
  ("float16", Float16),
  ("bfloat16", BFloat16),
  ("float32", Float32),
  ("float64", Float64),
  ("string", String),
  ("list", List),
  ("set", Set),
  ("map", Map),
  ("enum", Enum),
  ("named_enum", NamedEnum),
  ("struct", Struct),
  ("compatible_struct", CompatibleStruct),
  ("named_struct", NamedStruct),
  ("named_compatible_struct", NamedCompatibleStruct),
  ("ext", Ext),
  ("named_ext", NamedExt),
  ("union", Union),
  ("typed_union", TypedUnion),
  ("named_union", NamedUnion),
  ("none", NoneType),
  ("duration", Duration),
  ("timestamp", Timestamp),
  ("date", Date),
  ("decimal", Decimal),
  ("binary", Binary),
  ("array", Array),
  ("bool_array", BoolArray),
  ("int8_array", Int8Array),
  ("int16_array", Int16Array),
  ("int32_array", Int32Array),
  ("int64_array", Int64Array),
  ("uint8_array", UInt8Array),
  ("uint16_array", UInt16Array),
  ("uint32_array", UInt32Array),
  ("uint64_array", UInt64Array),
  ("float8_array", Float8Array),
  ("float16_array", Float16Array),
  ("bfloat16_array", BFloat16Array),
  ("float32_array", Float32Array),
  ("float64_array", Float64Array),
]

///|
fn name_of(ty : TypeId) -> String {
  for (name, one) in names {
    if one == ty {
      return name
    }
  }
  "unknown"
}

///|
fn ty_of_name(name : String) -> TypeId? {
  for (one, ty) in names {
    if one == name {
      return Some(ty)
    }
  }
  None
}

///|
/// The type ID a `@moonmodel.Type` goes out as.
pub fn TypeId::of_kind(kind : @moonmodel.Type) -> TypeId raise {
  match kind {
    Bool => TypeId::Bool
    Int => VarInt32
    Big => VarInt64
    Real => Float64
    Text => String
    Bytes => Binary
    Stamp => Timestamp
    List(_) => List
    Dict(_) => Map
    Ref(_) => Struct
    Nest(_) => Struct
    Any => raise Refused::Unsupported(kind="model kind any")
    Wire(layout) =>
      match (layout.kind, layout.bits, layout.unsigned) {
        (Int | Big, Some(8), false) => Int8
        (Int | Big, Some(16), false) => Int16
        (Int | Big, Some(32), false) => VarInt32
        (Int | Big, Some(64), false) => VarInt64
        (Int | Big, Some(8), true) => UInt8
        (Int | Big, Some(16), true) => UInt16
        (Int | Big, Some(32), true) => VarUInt32
        (Int | Big, Some(64), true) => VarUInt64
        (Real, Some(32), _) => Float32
        (inner, _, _) => TypeId::of_kind(inner)
      }
    Raw(raw) =>
      match raw {
        Object(fields) =>
          match fields.get("fory") {
            Some(String(name)) =>
              match ty_of_name(name) {
                Some(ty) => ty
                None => raise Refused::Unsupported(kind="model kind \{name}")
              }
            _ => raise Refused::Unsupported(kind="model kind raw")
          }
        _ => raise Refused::Unsupported(kind="model kind raw")
      }
  }
}

///|
/// The `@moonmodel.Type` a type ID stands for.
pub fn TypeId::kind(self : TypeId) -> @moonmodel.Type {
  match self {
    Bool => @moonmodel.Bool
    Int8 | Int16 | Int32 | VarInt32 | UInt8 | UInt16 | UInt32 | VarUInt32 =>
      @moonmodel.Int
    Int64 | VarInt64 | TaggedInt64 | UInt64 | VarUInt64 | TaggedUInt64 =>
      @moonmodel.Big
    Float8 | Float16 | BFloat16 | Float32 | Float64 => @moonmodel.Real
    String => @moonmodel.Text
    Binary => @moonmodel.Bytes
    Timestamp | Date => @moonmodel.Stamp
    List | Set => @moonmodel.List(@moonmodel.Any)
    Map => @moonmodel.Dict(@moonmodel.Any)
    _ =>
      match self.element() {
        Some(one) => @moonmodel.List(one.kind())
        None =>
          @moonmodel.Raw(Json::object({ "fory": Json::string(name_of(self)) }))
      }
  }
}
