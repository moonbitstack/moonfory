// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

// Pure zero-implementation facade re-exporting all public API from subpackages.

///|
pub using @wire {
  type TypeId,
  type Config,
  config,
  resolve,
  type Refused,
  type RefFlag,
  type Reader,
  type Writer,
  root_key,
  type MetaEncoding,
  type MetaString,
  type MetaStringTable,
  decode_meta_string,
  date_of_days,
  days_of_date,
  parts_of_moment,
  moment_of_parts,
  parts_of_span,
  span_of_parts,
}

///|
pub using @meta {
  type FieldMeta,
  type StructMeta,
  compare_field,
  compare_identifier,
  compare_text,
  snake,
  murmur3_low32,
  trait ExtCodec,
  type UnionMeta,
  type TypeResolver,
  write_named_header,
  read_named_header,
  type MetaContext,
  skip_wire_value,
  match_schemas,
  default_of_field,
}

///|
pub using @graph {
  trait Codec,
  type Shared,
  shared,
  type Value,
  write_message,
  read_message,
  dump,
  dumps,
  load,
  loads,
  write_value,
  write_value_data,
  read_value,
  write_body,
  read_body,
  half,
  bfloat,
  write_f32_array,
  read_f32_pod,
  write_f64_array,
  read_f64_pod,
  write_i32_array,
  read_i32_pod,
  write_i64_array,
  write_raw_array,
}

///|
pub using @row {
  type RowType,
  type RowField,
  type RowSchema,
  type RowValue,
  type Row,
  type RowWriter,
  type RowCursor,
  type RowListCursor,
  type RowStructCursor,
}
