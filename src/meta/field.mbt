// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One field of a struct: the `@moonmodel.Field` description plus wire metadata.
#derive(Eq, Debug)
pub(all) struct FieldMeta {
  /// The description: name, kind, nullability, documentation.
  desc : @moonmodel.Field
  /// The type ID the description's kind goes out as.
  ty : @wire.TypeId
  /// The tag ID, when the schema configures one.
  tag : Int32?
  /// Whether the value may be shared.
  track_ref : Bool
  /// The nested struct schema, when this field holds one.
  child : StructMeta?
  /// The element type of a list, when declared.
  element : @wire.TypeId?
}

///|
pub impl Show for FieldMeta with fn output(self, logger) {
  logger.write_string("\{self.to_repr()}")
}

///|
pub extend FieldMeta with Debug::{to_repr}

///|
pub extend FieldMeta with Show::{to_string, output}

///|
pub extend FieldMeta with Eq::{not_equal, equal}

///|
/// Build a field metadata record directly from name and wire type.
pub fn FieldMeta::new(
  name : String,
  ty : @wire.TypeId,
  tag? : Int32,
  nullable~ : Bool = false,
  track_ref~ : Bool = false,
  child? : StructMeta,
  element? : @wire.TypeId,
) -> FieldMeta {
  {
    desc: @moonmodel.Field::new(name, ty.kind(), nullable~),
    ty,
    tag,
    track_ref,
    child,
    element,
  }
}

///|
/// Build a field metadata record from a `@moonmodel.Field`.
pub fn FieldMeta::from(
  desc : @moonmodel.Field,
  tag? : Int32,
  track_ref~ : Bool = false,
  child? : StructMeta,
  element? : @wire.TypeId,
) -> FieldMeta raise {
  {
    desc,
    ty: @wire.TypeId::of_kind(desc.kind),
    tag,
    track_ref,
    child,
    element,
  }
}

///|
/// The field's name.
pub fn FieldMeta::name(self : FieldMeta) -> String {
  self.desc.name
}

///|
/// The field's `@moonmodel.Type`.
pub fn FieldMeta::kind(self : FieldMeta) -> @moonmodel.Type {
  self.desc.kind
}

///|
/// Whether the field may be null.
pub fn FieldMeta::nullable(self : FieldMeta) -> Bool {
  self.desc.nullable
}

///|
/// The field's canonical ordering identifier: tag number or `snake_case` name.
pub fn FieldMeta::identifier(self : FieldMeta) -> String {
  match self.tag {
    Some(t) => t.to_string()
    None => snake(self.desc.name)
  }
}

///|
/// Convert `camelCase` or `HTTPServer` to `snake_case`.
pub fn snake(name : String) -> String {
  let chars = name.to_array()
  let out = StringBuilder()
  let mut previous_was_word = false
  for i in 0..<chars.length() {
    let c = chars[i]
    let upper = c >= 'A' && c <= 'Z'
    if upper {
      let next_is_lower = i + 1 < chars.length() &&
        chars[i + 1] >= 'a' &&
        chars[i + 1] <= 'z'
      if previous_was_word && next_is_lower {
        out.write_char('_')
      }
      out.write_char(lower(c))
      previous_was_word = true
    } else {
      let is_word = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
      out.write_char(c)
      previous_was_word = is_word
    }
  }
  out.to_string()
}

///|
fn lower(c : Char) -> Char {
  if c >= 'A' && c <= 'Z' {
    (c.to_int() + 32).unsafe_to_char()
  } else {
    c
  }
}

///|
/// Compare two fields by canonical identifier alone (tag before name).
pub fn compare_identifier(a : FieldMeta, b : FieldMeta) -> Int32 {
  match (a.tag, b.tag) {
    (Some(x), Some(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    (Some(_), None) => -1
    (None, Some(_)) => 1
    (None, None) => compare_text(snake(a.desc.name), snake(b.desc.name))
  }
}

///|
/// Lexicographical string comparison (code point order).
pub fn compare_text(a : String, b : String) -> Int32 {
  let x = a.to_array()
  let y = b.to_array()
  let n = if x.length() < y.length() { x.length() } else { y.length() }
  for i in 0..<n {
    let d = x[i].to_int() - y[i].to_int()
    if d != 0 {
      return d
    }
  }
  x.length() - y.length()
}

///|
/// Compare two fields by the cross-language Fory field order specification.
pub fn compare_field(a : FieldMeta, b : FieldMeta) -> Int32 {
  let group = fn(f : FieldMeta) -> Int32 {
    if !f.ty.is_primitive() {
      2
    } else if f.nullable() {
      1
    } else {
      0
    }
  }
  let ga = group(a)
  let gb = group(b)
  if ga != gb {
    return ga - gb
  }
  if ga < 2 {
    let ca = if a.ty.is_compressed() { 1 } else { 0 }
    let cb = if b.ty.is_compressed() { 1 } else { 0 }
    if ca != cb {
      return ca - cb
    }
    let sa = match a.ty.fixed_size() {
      Some(n) => n
      None => 0
    }
    let sb = match b.ty.fixed_size() {
      Some(n) => n
      None => 0
    }
    if sa != sb {
      return sb - sa
    }
    if a.ty.code() != b.ty.code() {
      return a.ty.code() - b.ty.code()
    }
  }
  compare_identifier(a, b)
}
