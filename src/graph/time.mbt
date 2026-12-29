// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A date travels as DATE (epoch days, varint64).
pub impl Codec for @moondate.Date with fn ty(_self) {
  @wire.TypeId::Date
}

///|
pub impl Codec for @moondate.Date with fn write_data(self, w) {
  w.write_var_i64(@wire.days_of_date(self))
}

///|
pub impl Codec for @moondate.Date with fn read_data(r, _ty) {
  @wire.date_of_days(r.read_var_i64())
}

///|
/// A moment travels as TIMESTAMP (epoch seconds int64, nanos uint32).
pub impl Codec for @moondate.Moment with fn ty(_self) {
  @wire.TypeId::Timestamp
}

///|
pub impl Codec for @moondate.Moment with fn write_data(self, w) {
  let (seconds, nanos) = @wire.parts_of_moment(self)
  w.write_i64(seconds)
  w.write_u32(nanos.reinterpret_as_uint())
}

///|
pub impl Codec for @moondate.Moment with fn read_data(r, _ty) {
  let seconds = r.read_i64()
  let nanos = r.read_u32().reinterpret_as_int()
  @wire.moment_of_parts(seconds, nanos)
}

///|
/// A span travels as DURATION (seconds varint64, nanos int32).
pub impl Codec for @moondate.Span with fn ty(_self) {
  @wire.TypeId::Duration
}

///|
pub impl Codec for @moondate.Span with fn write_data(self, w) {
  let (seconds, nanos) = @wire.parts_of_span(self)
  w.write_var_i64(seconds)
  w.write_i32(nanos)
}

///|
pub impl Codec for @moondate.Span with fn read_data(r, _ty) {
  let seconds = r.read_var_i64()
  let nanos = r.read_i32()
  @wire.span_of_parts(seconds, nanos)
}
