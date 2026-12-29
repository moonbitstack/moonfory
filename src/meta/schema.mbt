// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A struct type: shared `@moonmodel.Model`, user type ID, and per-field wire metadata.
#derive(Eq, Debug)
pub struct StructMeta {
  /// The description: the type's name, documentation, and fields.
  model_ : @moonmodel.Model
  /// The user type ID written after the type ID byte in same-schema mode.
  id_ : Int32
  /// Per field, in declaration order.
  wire_ : Array[(@wire.TypeId, Int32?, Bool, StructMeta?, @wire.TypeId?)]
}

///|
pub impl Show for StructMeta with fn output(self, logger) {
  logger.write_string("\{self.to_repr()}")
}

///|
pub extend StructMeta with Debug::{to_repr}

///|
pub extend StructMeta with Show::{to_string, output}

///|
pub extend StructMeta with Eq::{not_equal, equal}

///|
/// Build a struct schema field by field.
pub fn StructMeta::new(
  name : String,
  user : Int32,
  fields : Array[FieldMeta],
) -> StructMeta {
  let descs : Array[@moonmodel.Field] = []
  let wire : Array[(@wire.TypeId, Int32?, Bool, StructMeta?, @wire.TypeId?)] = []
  for f in fields {
    descs.push(f.desc)
    wire.push((f.ty, f.tag, f.track_ref, f.child, f.element))
  }
  { model_: @moonmodel.Model::new(name, descs), id_: user, wire_: wire, }
}

///|
/// Build a struct schema from a `@moonmodel.Model`.
pub fn StructMeta::of(
  model : @moonmodel.Model,
  user~ : Int32,
  tags~ : Map[String, Int32] = {},
  refs~ : Array[String] = [],
  children~ : Array[StructMeta] = [],
) -> StructMeta raise {
  let wire : Array[(@wire.TypeId, Int32?, Bool, StructMeta?, @wire.TypeId?)] = []
  for f in model.fields {
    wire.push(
      (
        @wire.TypeId::of_kind(f.kind),
        tags.get(f.name),
        refs.contains(f.name),
        child_of(f.kind, children),
        element_of(f.kind),
      ),
    )
  }
  { model_: model, id_: user, wire_: wire, }
}

///|
fn element_of(kind : @moonmodel.Type) -> @wire.TypeId? {
  match kind {
    List(inner) =>
      match inner {
        Any => None
        _ => Some(@wire.TypeId::of_kind(inner)) catch { _ => None }
      }
    _ => None
  }
}

///|
fn child_of(
  kind : @moonmodel.Type,
  children : Array[StructMeta],
) -> StructMeta? {
  match kind {
    Ref(name) => {
      let mut found = None
      for c in children {
        if c.name() == name {
          found = Some(c)
        }
      }
      found
    }
    Nest(model) => {
      let mut found = None
      for c in children {
        if c.name() == model.name {
          found = Some(c)
        }
      }
      found
    }
    _ => None
  }
}

///|
/// The struct's name.
pub fn StructMeta::name(self : StructMeta) -> String {
  self.model_.name
}

///|
/// The user type ID the struct is registered under.
pub fn StructMeta::user(self : StructMeta) -> Int32 {
  self.id_
}

///|
/// The underlying `@moonmodel.Model`.
pub fn StructMeta::model(self : StructMeta) -> @moonmodel.Model {
  self.model_
}

///|
/// The fields in declaration order.
pub fn StructMeta::fields(self : StructMeta) -> Array[FieldMeta] {
  let out : Array[FieldMeta] = []
  for i in 0..<self.model_.fields.length() {
    let (ty, tag, track_ref, child, element) = self.wire_[i]
    out.push({
      desc: self.model_.fields[i],
      ty,
      tag,
      track_ref,
      child,
      element,
    })
  }
  out
}

///|
/// Declaration indices sorted into canonical Fory wire order.
pub fn StructMeta::order(self : StructMeta) -> Array[Int32] {
  let fields = self.fields()
  let indices : Array[Int32] = []
  for i in 0..<fields.length() {
    indices.push(i)
  }
  indices.sort_by(fn(a, b) { compare_field(fields[a], fields[b]) })
  indices
}

///|
/// The fields sorted into canonical Fory wire order.
pub fn StructMeta::ordered(self : StructMeta) -> Array[FieldMeta] {
  let fields = self.fields()
  let out : Array[FieldMeta] = []
  for i in self.order() {
    out.push(fields[i])
  }
  out
}

///|
/// Look up a field by name.
pub fn StructMeta::find(self : StructMeta, name : String) -> FieldMeta? {
  for f in self.fields() {
    if f.desc.name == name {
      return Some(f)
    }
  }
  None
}
