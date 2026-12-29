// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Open extension codec contract for custom external types registered in `TypeResolver`.
pub(open) trait ExtCodec {
  /// Extension type identifier (user type ID or named key).
  fn ext_id(Self) -> Int32
  /// Encode the extension payload after its type header.
  fn write_ext(Self, @wire.Writer) -> Unit raise
  /// Decode the extension payload from the wire.
  fn read_ext(Self, @wire.Reader) -> Bytes raise
}

///|
/// Metadata for a polymorphic tagged union (`TypedUnion` / `NamedUnion`).
#derive(Eq, Debug)
pub(all) struct UnionMeta {
  /// User type ID for numeric mode.
  id : Int32
  /// Namespace for named mode.
  ns : String
  /// Type name for named mode.
  name : String
  /// Variant index -> wire type ID mapping.
  variants : Array[(Int32, String, @wire.TypeId)]
}

///|
pub extend UnionMeta with Eq::{not_equal, equal}

///|
pub extend UnionMeta with Debug::{to_repr}

///|
/// Create a polymorphic union descriptor.
pub fn UnionMeta::new(
  id : Int32,
  name : String,
  variants : Array[(Int32, String, @wire.TypeId)],
  ns~ : String = "",
) -> UnionMeta {
  { id, ns, name, variants, }
}

///|
/// Look up a union variant by its ordinal tag.
pub fn UnionMeta::find_tag(
  self : UnionMeta,
  tag : Int32,
) -> (String, @wire.TypeId)? {
  for (id, vname, ty) in self.variants {
    if id == tag {
      return Some((vname, ty))
    }
  }
  None
}

///|
/// Dynamic type & polymorphic union registry supporting both numeric
/// `user_type_id` and `(namespace, type_name)` lookup modes.
pub struct TypeResolver {
  by_id : Map[Int32, StructMeta]
  by_name : Map[String, StructMeta]
  unions_id : Map[Int32, UnionMeta]
  unions_name : Map[String, UnionMeta]
  exts_id : Map[Int32, &ExtCodec]
  exts_name : Map[String, &ExtCodec]
}

///|
/// Create an empty `TypeResolver`.
pub fn TypeResolver::new() -> TypeResolver {
  {
    by_id: Map([]),
    by_name: Map([]),
    unions_id: Map([]),
    unions_name: Map([]),
    exts_id: Map([]),
    exts_name: Map([]),
  }
}

///|
fn qual_key(ns : String, name : String) -> String {
  if ns.length() == 0 {
    name
  } else {
    ns + "::" + name
  }
}

///|
/// Register a struct schema by numeric ID and optional `(namespace, type_name)`.
pub fn TypeResolver::register_struct(
  self : TypeResolver,
  meta : StructMeta,
  ns~ : String = "",
  name? : String,
) -> Unit {
  self.by_id.set(meta.user(), meta)
  let tname = name.unwrap_or(meta.name())
  self.by_name.set(qual_key(ns, tname), meta)
}

///|
/// Register a polymorphic union by numeric ID and `(namespace, name)`.
pub fn TypeResolver::register_union(
  self : TypeResolver,
  meta : UnionMeta,
) -> Unit {
  self.unions_id.set(meta.id, meta)
  self.unions_name.set(qual_key(meta.ns, meta.name), meta)
}

///|
/// Register a custom `ExtCodec` by numeric ID and optional `(namespace, name)`.
pub fn TypeResolver::register_ext(
  self : TypeResolver,
  codec : &ExtCodec,
  ns~ : String = "",
  name? : String,
) -> Unit {
  let id = codec.ext_id()
  self.exts_id.set(id, codec)
  match name {
    Some(n) => self.exts_name.set(qual_key(ns, n), codec)
    None => ()
  }
}

///|
/// Resolve a struct schema by numeric `user_type_id`.
pub fn TypeResolver::struct_by_id(
  self : TypeResolver,
  id : Int32,
) -> StructMeta? {
  self.by_id.get(id)
}

///|
/// Resolve a struct schema by `(namespace, type_name)`.
pub fn TypeResolver::struct_by_name(
  self : TypeResolver,
  ns : String,
  name : String,
) -> StructMeta? {
  self.by_name.get(qual_key(ns, name))
}

///|
/// Resolve a polymorphic union by numeric ID.
pub fn TypeResolver::union_by_id(self : TypeResolver, id : Int32) -> UnionMeta? {
  self.unions_id.get(id)
}

///|
/// Resolve a polymorphic union by `(namespace, type_name)`.
pub fn TypeResolver::union_by_name(
  self : TypeResolver,
  ns : String,
  name : String,
) -> UnionMeta? {
  self.unions_name.get(qual_key(ns, name))
}

///|
/// Resolve a custom `ExtCodec` by numeric ID.
pub fn TypeResolver::ext_by_id(self : TypeResolver, id : Int32) -> &ExtCodec? {
  self.exts_id.get(id)
}

///|
/// Resolve a custom `ExtCodec` by `(namespace, type_name)`.
pub fn TypeResolver::ext_by_name(
  self : TypeResolver,
  ns : String,
  name : String,
) -> &ExtCodec? {
  self.exts_name.get(qual_key(ns, name))
}

///|
/// Write a named struct header using compressed `MetaString` namespace and name.
pub fn write_named_header(
  w : @wire.Writer,
  ty : @wire.TypeId,
  ns : String,
  name : String,
  table : @wire.MetaStringTable,
) -> Unit {
  w.write_type_id(ty)
  table.write(w, ns)
  table.write(w, name)
}

///|
/// Read a named struct header encoded with compressed `MetaString` values.
pub fn read_named_header(
  r : @wire.Reader,
  table : @wire.MetaStringTable,
) -> (String, String) raise {
  let ns = table.read(r)
  let name = table.read(r)
  (ns, name)
}
