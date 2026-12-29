// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A value that may be written more than once, or participate in a cycle.
#derive(Eq, Debug)
pub(all) struct Shared[T] {
  key : Int32
  value : T
}

///|
pub extend Shared with Debug::{to_repr}

///|
pub extend Shared with Eq::{not_equal, equal}

///|
/// Wrap a value with an explicit sharing key.
pub fn[T] shared(key : Int32, value : T) -> Shared[T] {
  { key, value, }
}

///|
pub impl[T : Codec] Codec for Shared[T] with fn ty(self) -> @wire.TypeId {
  self.value.ty()
}

///|
pub impl[T : Codec] Codec for Shared[T] with fn write_data(
  self : Shared[T],
  w : @wire.Writer,
) -> Unit raise {
  if w.config.track_ref {
    if w.write_tracked(self.key) {
      self.value.write_data(w)
    }
  } else {
    w.write_byte(0xFF)
    self.value.write_data(w)
  }
}

///|
pub impl[T : Codec] Codec for Shared[T] with fn read_data(
  r : @wire.Reader,
  ty : @wire.TypeId,
) -> Shared[T] raise {
  match r.read_ref_flag() {
    Null => raise @wire.Refused::BadEncoding(at=r.offset(), got=-3)
    Ref(id~) => {
      let saved = r.enter_ref(id)
      let value = T::read_data(r, ty)
      r.leave_ref(saved)
      { key: id, value, }
    }
    NotNull => { key: -1, value: T::read_data(r, ty), }
    RefValue(id~) => { key: id, value: T::read_data(r, ty), }
  }
}

///|
pub extend Shared with Codec::{write_data, ty, read_data}
