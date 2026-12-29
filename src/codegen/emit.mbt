// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn emit_field_write(f : @meta.FieldMeta) -> String {
  let n = "self." + f.name()
  match f.ty {
    Bool => "w.write_bool(\{n})"
    Int8 => "w.write_i8(\{n})"
    Int16 => "w.write_i16(\{n})"
    Int32 => "w.write_i32(\{n})"
    VarInt32 => "w.write_var_i32(\{n})"
    Int64 => "w.write_i64(\{n})"
    VarInt64 => "w.write_var_i64(\{n})"
    TaggedInt64 => "w.write_tagged_i64(\{n})"
    UInt8 => "w.write_u8(\{n}.to_int())"
    UInt16 => "w.write_u16(\{n})"
    UInt32 => "w.write_u32(\{n})"
    VarUInt32 => "w.write_var_u32(\{n})"
    UInt64 => "w.write_u64(\{n})"
    VarUInt64 => "w.write_var_u64(\{n})"
    TaggedUInt64 => "w.write_tagged_u64(\{n})"
    Float32 => "w.write_f32(\{n})"
    Float64 => "w.write_f64(\{n})"
    String => "w.write_string(\{n})"
    Binary => "w.write_binary(\{n})"
    _ => "Codec::write_data(\{n}, w)"
  }
}

///|
fn emit_field_read(f : @meta.FieldMeta) -> String {
  match f.ty {
    Bool => "r.read_bool()"
    Int8 => "r.read_i8()"
    Int16 => "r.read_i16()"
    Int32 => "r.read_i32()"
    VarInt32 => "r.read_var_i32()"
    Int64 => "r.read_i64()"
    VarInt64 => "r.read_var_i64()"
    TaggedInt64 => "r.read_tagged_i64()"
    UInt8 => "r.read_u8().to_byte()"
    UInt16 => "r.read_u16()"
    UInt32 => "r.read_u32()"
    VarUInt32 => "r.read_var_u32()"
    UInt64 => "r.read_u64()"
    VarUInt64 => "r.read_var_u64()"
    TaggedUInt64 => "r.read_tagged_u64()"
    Float32 => "r.read_f32()"
    Float64 => "r.read_f64()"
    String => "r.read_string()"
    Binary => "r.read_binary()"
    _ => "Codec::read_data(r, @moonfory.TypeId::\{f.ty})"
  }
}

///|
/// Emit static zero-reflection `Codec` implementation for a `#fory.struct` / `#fory.derive` spec.
pub fn emit_struct(spec : Spec) -> String {
  let ordered = spec.meta.ordered()
  let hash = spec.meta.hash()
  let sb = StringBuilder()
  sb.write_string("///|\n")
  sb.write_string(
    "pub impl @moonfory.Codec for \{spec.name} with fn ty(_self) -> @moonfory.TypeId {\n",
  )
  sb.write_string("  Struct\n}\n\n")
  sb.write_string("///|\n")
  sb.write_string(
    "pub impl @moonfory.Codec for \{spec.name} with fn write_data(self, w : @moonfory.Writer) -> Unit raise {\n",
  )
  sb.write_string("  w.write_var_u32(\{spec.user_id}U)\n")
  sb.write_string("  w.write_i32(\{hash})\n")
  for f in ordered {
    if f.nullable() {
      sb.write_string("  match self.\{f.name()} {\n")
      sb.write_string("    None => w.write_byte(0xFD)\n")
      sb.write_string("    Some(v) => {\n      w.write_byte(0xFF)\n")
      sb.write_string("      @moonfory.Codec::write_data(v, w)\n    }\n  }\n")
    } else {
      sb.write_string("  \{emit_field_write(f)}\n")
    }
  }
  sb.write_string("}\n\n")
  sb.write_string("///|\n")
  sb.write_string(
    "pub impl @moonfory.Codec for \{spec.name} with fn read_data(r : @moonfory.Reader, _ty : @moonfory.TypeId) -> \{spec.name} raise {\n",
  )
  sb.write_string("  let _ = r.read_var_u32()\n")
  sb.write_string("  let _ = r.read_i32()\n")
  for f in ordered {
    if f.nullable() {
      sb.write_string(
        "  let \{f.name()} = match r.read_ref_flag() {\n    Null => None\n    _ => Some(@moonfory.Codec::read_data(r, @moonfory.TypeId::\{f.ty}))\n  }\n",
      )
    } else {
      sb.write_string("  let \{f.name()} = \{emit_field_read(f)}\n")
    }
  }
  sb.write_string("  { ")
  for i in 0..<spec.meta.fields().length() {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(spec.meta.fields()[i].name())
  }
  sb.write_string(" }\n}\n")
  sb.to_string()
}

///|
/// Emit static tagged `Codec` implementation for a `#fory.union` enum spec.
pub fn emit_union(spec : Spec) -> String {
  let sb = StringBuilder()
  sb.write_string("///|\n")
  sb.write_string(
    "pub impl @moonfory.Codec for \{spec.name} with fn ty(_self) -> @moonfory.TypeId {\n",
  )
  sb.write_string("  Enum\n}\n\n")
  sb.write_string("///|\n")
  sb.write_string(
    "pub impl @moonfory.Codec for \{spec.name} with fn write_data(self, w : @moonfory.Writer) -> Unit raise {\n",
  )
  sb.write_string("  w.write_var_u32(\{spec.user_id}U)\n")
  sb.write_string("  let tag : UInt32 = match self {\n")
  for (tag, vname) in spec.variants {
    sb.write_string("    \{vname} => \{tag}U\n")
  }
  sb.write_string("  }\n  w.write_var_u32(tag)\n}\n\n")
  sb.write_string("///|\n")
  sb.write_string(
    "pub impl @moonfory.Codec for \{spec.name} with fn read_data(r : @moonfory.Reader, _ty : @moonfory.TypeId) -> \{spec.name} raise {\n",
  )
  sb.write_string("  let _ = r.read_var_u32()\n")
  sb.write_string("  let tag = r.read_var_u32().reinterpret_as_int()\n")
  sb.write_string("  match tag {\n")
  for (tag, vname) in spec.variants {
    sb.write_string("    \{tag} => \{vname}\n")
  }
  sb.write_string(
    "    _ => raise @moonfory.Refused::BadEncoding(at=r.offset(), got=tag)\n  }\n}\n",
  )
  sb.to_string()
}

///|
/// Emit MoonBit source for all collected Fory specs.
pub fn emit_all(specs : Array[Spec]) -> String {
  let sb = StringBuilder()
  sb.write_string("// Generated by moonfory/cmd/fory — DO NOT EDIT\n\n")
  for spec in specs {
    match spec.kind {
      Struct => sb.write_string(emit_struct(spec))
      Union => sb.write_string(emit_union(spec))
    }
    sb.write_string("\n")
  }
  sb.to_string()
}

///|
/// `@moonast/gen.Generator` implementation driving `moonfory/cmd/fory`.
pub struct ForyGen {
  unit : Unit
}

///|
pub fn ForyGen::new() -> ForyGen {
  { unit: (), }
}

///|
pub impl @gen.Generator for ForyGen with fn name(_self) -> String {
  "fory"
}

///|
pub impl @gen.Generator for ForyGen with fn generate(
  _self,
  decls : Array[@gen.Decl],
) -> @quote.Code raise {
  let specs = collect_specs(decls)
  let code = emit_all(specs)
  @quote.items(code).render()
}
