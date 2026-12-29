// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The day count of a date, as the wire carries it: days since 1970-01-01.
pub fn date_of_days(days : Int64) -> @moondate.Date {
  @moondate.Date::of_days(days.to_int())
}

///|
/// The days since 1970-01-01 for a date.
pub fn days_of_date(date : @moondate.Date) -> Int64 {
  date.days().to_int64()
}

///|
/// The whole seconds and the sub-second nanoseconds of a moment.
pub fn parts_of_moment(moment : @moondate.Moment) -> (Int64, Int32) {
  let seconds = match moment.epoch() {
    Some(s) => s
    None => 0L
  }
  let nanos = (moment.time().nanos() % 1_000_000_000L).to_int()
  (seconds, nanos)
}

///|
/// The moment `seconds` after the epoch, plus `nanos` nanoseconds.
pub fn moment_of_parts(seconds : Int64, nanos : Int32) -> @moondate.Moment {
  @moondate.Moment::of_epoch(seconds, nano=nanos)
}

///|
/// The whole seconds and the sub-second nanoseconds of a span.
pub fn parts_of_span(span : @moondate.Span) -> (Int64, Int32) {
  let n = span.nanos
  let mut seconds = n / 1_000_000_000L
  let mut nanos = n % 1_000_000_000L
  if nanos < 0L {
    nanos = nanos + 1_000_000_000L
    seconds = seconds - 1L
  }
  (seconds, nanos.to_int())
}

///|
/// The span from `seconds` and `nanos`.
pub fn span_of_parts(seconds : Int64, nanos : Int32) -> @moondate.Span {
  @moondate.Span::new(seconds~, nanos=nanos.to_int64())
}
