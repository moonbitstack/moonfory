// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Convert a `@moonmodel.Type` into a Fory standard row type.
pub fn RowType::of_kind(
  kind : @moonmodel.Type,
  format? : String,
  defs? : Map[String, @moonmodel.Model],
) -> RowType raise {
  let table = defs.unwrap_or(Map([]))
  row_type_of_kind(kind, format, table, [])
}

///|
fn row_type_of_kind(
  kind : @moonmodel.Type,
  format : String?,
  defs : Map[String, @moonmodel.Model],
  visiting : Array[String],
) -> RowType raise {
  match kind {
    Bool => RowType::Bool
    Int => RowType::Int32
    Big => RowType::Int64
    Real => RowType::Float64
    Text =>
      match format {
        Some("date") => RowType::Date
        Some("duration") => RowType::Duration
        _ => RowType::String
      }
    Bytes => RowType::Binary
    Stamp => RowType::Timestamp
    List(inner) => RowType::Array(row_type_of_kind(inner, None, defs, visiting))
    Dict(val) =>
      RowType::Map(RowType::String, row_type_of_kind(val, None, defs, visiting))
    Nest(nested) => RowType::Struct(row_fields_of_model(nested, defs, visiting))
    Ref(name) => {
      if visiting.contains(name) {
        raise @wire.Refused::Unsupported(kind="recursive model ref \{name}")
      }
      match defs.get(name) {
        Some(target) => {
          visiting.push(name)
          let fields = row_fields_of_model(target, defs, visiting)
          ignore(visiting.pop())
          RowType::Struct(fields)
        }
        None =>
          raise @wire.Refused::Unsupported(kind="unresolved model ref \{name}")
      }
    }
    Wire(layout) =>
      if layout.unsigned {
        raise @wire.Refused::Unsupported(kind="unsigned row wire integer")
      } else {
        match (layout.kind, layout.bits) {
          (Int | Big, Some(8)) => RowType::Int8
          (Int | Big, Some(16)) => RowType::Int16
          (Int | Big, Some(32)) => RowType::Int32
          (Int | Big, Some(64)) => RowType::Int64
          (Real, Some(32)) => RowType::Float32
          (Real, Some(64)) => RowType::Float64
          (inner, _) => row_type_of_kind(inner, format, defs, visiting)
        }
      }
    Any => raise @wire.Refused::Unsupported(kind="row kind any")
    Raw(_) => raise @wire.Refused::Unsupported(kind="row kind raw")
  }
}

///|
fn row_fields_of_model(
  model : @moonmodel.Model,
  defs : Map[String, @moonmodel.Model],
  visiting : Array[String],
) -> Array[RowField] raise {
  let fields = []
  for field in model.fields {
    fields.push({
      name: field.name,
      ty: row_type_of_kind(field.kind, field.check.format, defs, visiting),
      nullable: field.nullable || !field.required,
    })
  }
  fields
}

///|
/// Build a `RowSchema` directly from a `@moonmodel.Model`.
pub fn RowSchema::of_model(
  model : @moonmodel.Model,
  defs? : Map[String, @moonmodel.Model],
) -> RowSchema raise {
  let table = defs.unwrap_or(Map([]))
  { fields: row_fields_of_model(model, table, [model.name]), }
}

///|
fn row_type_of_slot(kind : @mrow.SlotKind) -> RowType {
  match kind {
    Bool => RowType::Bool
    Int8 => RowType::Int8
    Int16 => RowType::Int16
    Int32 => RowType::Int32
    Int64 => RowType::Int64
    Float32 => RowType::Float32
    Float64 => RowType::Float64
    String => RowType::String
    Binary => RowType::Binary
    Timestamp => RowType::Timestamp
    Date => RowType::Date
    Duration => RowType::Duration
    Array(inner) => RowType::Array(row_type_of_slot(inner))
    Map(k, v) => RowType::Map(row_type_of_slot(k), row_type_of_slot(v))
    Struct(slots) => RowType::Struct(row_fields_of_slots(slots))
  }
}

///|
fn row_fields_of_slots(slots : Array[@mrow.Slot]) -> Array[RowField] {
  slots.map(fn(slot) {
    {
      name: slot.name,
      ty: row_type_of_slot(slot.kind),
      nullable: slot.nullable,
    }
  })
}

///|
/// Losslessly convert a `@moonmodel/row.Layout` into a Fory `RowSchema`.
pub fn RowSchema::of_layout(layout : @mrow.Layout) -> RowSchema {
  { fields: row_fields_of_slots(layout.slots), }
}
