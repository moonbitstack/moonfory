// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Attribute metadata extracted from `#fory.derive`, `#fory.struct`, or `#fory.union`.
#derive(Eq, Debug)
pub(all) enum Kind {
  Struct
  Union
}

///|
pub extend Kind with Eq::{not_equal, equal}

///|
pub extend Kind with Debug::{to_repr}

///|
/// Parsed declaration ready for static Fory codec generation.
#derive(Eq, Debug)
pub(all) struct Spec {
  name : String
  kind : Kind
  user_id : Int32
  meta : @meta.StructMeta
  variants : Array[(Int32, String)]
}

///|
pub extend Spec with Eq::{not_equal, equal}

///|
pub extend Spec with Debug::{to_repr}

///|
fn parse_int_or(text : String, fallback : Int32) -> Int32 {
  let chars = text.to_array()
  if chars.length() == 0 {
    return fallback
  }
  let mut acc = 0
  let mut neg = false
  let mut start = 0
  if chars[0] == '-' {
    neg = true
    start = 1
  }
  for i in start..<chars.length() {
    let d = chars[i].to_int() - 48
    if d < 0 || d > 9 {
      return fallback
    }
    acc = acc * 10 + d
  }
  if neg {
    -acc
  } else {
    acc
  }
}

///|
/// Map a MoonBit source type annotation string to a Fory `TypeId`.
pub fn type_of_name(ty : String) -> @wire.TypeId {
  let clean = ty.trim().to_owned()
  if clean == "Bool" {
    Bool
  } else if clean == "Byte" {
    UInt8
  } else if clean == "Int" || clean == "Int32" {
    Int32
  } else if clean == "Int64" {
    Int64
  } else if clean == "UInt" || clean == "UInt32" {
    UInt32
  } else if clean == "UInt64" {
    UInt64
  } else if clean == "Float" {
    Float32
  } else if clean == "Double" {
    Float64
  } else if clean == "String" {
    String
  } else if clean == "Bytes" {
    Binary
  } else if clean.has_prefix("Array[") {
    List
  } else if clean.has_prefix("Map[") {
    Map
  } else if clean.has_prefix("Set[") {
    Set
  } else {
    Struct
  }
}

///|
/// Extract `#fory.derive` / `#fory.struct` / `#fory.union` specs from parsed declarations.
pub fn collect_specs(decls : Array[@gen.Decl]) -> Array[Spec] {
  let specs : Array[Spec] = []
  let mut next_id = 1
  for decl in decls {
    let attrs = decl.attrs()
    let has_derive = @attr.find(attrs, "fory.derive") is Some(_)
    let has_struct = @attr.find(attrs, "fory.struct") is Some(_)
    let has_union = @attr.find(attrs, "fory.union") is Some(_)
    if !has_derive && !has_struct && !has_union {
      continue
    }
    let id_attr = match @attr.find(attrs, "fory.struct") {
      Some(a) => Some(a)
      None =>
        match @attr.find(attrs, "fory.union") {
          Some(a) => Some(a)
          None => @attr.find(attrs, "fory.derive")
        }
    }
    let user_id = match id_attr {
      Some(a) => {
        let spec = @attr.Spec::new(a.raw).optional("id", @attr.Kind::Str)
        match (Some(spec.bind(a)) catch { _ => None }) {
          Some(args) =>
            match args.str("id") {
              Some(s) => parse_int_or(s, next_id)
              None => next_id
            }
          None => next_id
        }
      }
      None => next_id
    }
    next_id = user_id + 1
    match decl {
      Struct(name~, fields~, ..) => {
        let fmetas : Array[@meta.FieldMeta] = []
        for f in fields {
          let nullable = f.optional || f.ty.has_suffix("?")
          let base_ty = if f.ty.has_suffix("?") {
            let cs = f.ty.to_array()
            let sb = StringBuilder()
            for i in 0..<(cs.length() - 1) {
              sb.write_char(cs[i])
            }
            sb.to_string()
          } else {
            f.ty
          }
          fmetas.push(
            @meta.FieldMeta::new(f.name, type_of_name(base_ty), nullable~),
          )
        }
        let meta = @meta.StructMeta::new(name, user_id, fmetas)
        specs.push({ name, kind: Struct, user_id, meta, variants: [], })
      }
      Enum(name~, cases~, ..) => {
        let variants : Array[(Int32, String)] = []
        for i in 0..<cases.length() {
          variants.push((i, cases[i].name))
        }
        let meta = @meta.StructMeta::new(name, user_id, [])
        specs.push({ name, kind: Union, user_id, meta, variants, })
      }
      _ => ()
    }
  }
  specs
}
