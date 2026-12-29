// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// What the byte before a value can say about it.
#derive(Eq, Debug)
pub(all) enum RefFlag {
  /// `0xFD`: there is no value.
  Null
  /// `0xFE`: a reference to a value already written.
  Ref(id~ : Int32)
  /// `0xFF`: a non-null untracked value.
  NotNull
  /// `0x00`: a non-null value that may be referenced later.
  RefValue(id~ : Int32)
}

///|
pub extend RefFlag with Eq::{not_equal, equal}

///|
pub extend RefFlag with Debug::{to_repr}

///|
/// Low-level byte reader carrying budget counters and reference replay state.
///
/// Higher layers (`meta`, `graph`) own schemas and dynamic value nodes; keeping
/// this struct generic over the node slot avoids a cyclic dependency between
/// `wire` and `graph`.
pub(all) struct Reader {
  /// The zero-copy bytes view being read.
  view : BytesView
  /// What this message is read under.
  config : Config
  /// Where the next byte is.
  mut at : Int32
  /// Where the value of each reference id starts.
  refs : Array[Int32]
  /// How deep in a replay this read is.
  mut replay : Int32
  /// The offsets of the replays above this one, for cycle detection.
  replaying : Array[Int32]
  /// How deep in the nesting this read is.
  mut depth : Int32
  /// How many bytes of variable-length payload have been declared so far.
  mut spent : Int32
  /// Type-erased container nodes indexed by reference id (managed by `graph`).
  nodes : Map[Int32, Int32]
  /// Registered struct schema ids (managed by `graph`).
  meta_ids : Array[Int32]
}

///|
/// Create a reader at the start of a zero-copy `BytesView`.
pub fn Reader::new(
  view : BytesView,
  config~ : Config = Config::new(),
) -> Reader {
  {
    view,
    config,
    at: 0,
    refs: [],
    replay: 0,
    replaying: [],
    depth: 0,
    spent: 0,
    nodes: Map([]),
    meta_ids: [],
  }
}

///|
/// Where the next byte is.
pub fn Reader::offset(self : Reader) -> Int32 {
  self.at
}

///|
/// How many bytes are still unread.
pub fn Reader::remaining(self : Reader) -> Int32 {
  self.view.length() - self.at
}

///|
/// Whether every byte has been read.
pub fn Reader::is_done(self : Reader) -> Bool {
  self.at >= self.view.length()
}

///|
/// The header byte, checked against `config.xlang`.
pub fn Reader::read_head(self : Reader) -> Unit raise {
  let at = self.at
  let v = self.read_byte()
  if self.config.xlang && (v & 0x01) == 0 {
    raise Refused::BadHeader(at~, got=v)
  }
}

///|
/// Where the value of a reference id starts.
pub fn Reader::ref_offset(self : Reader, id : Int32) -> Int32 raise {
  if id < 0 || id >= self.refs.length() {
    raise Refused::BadRef(at=self.at, got=id)
  }
  self.refs[id]
}

///|
/// Put the reader back at `at`.
pub fn Reader::seek(self : Reader, at : Int32) -> Unit {
  self.at = at
}

///|
/// Enter a replay of reference `id`, catching cycles into in-flight values.
pub fn Reader::enter_ref(self : Reader, id : Int32) -> Int32 raise {
  let offset = self.ref_offset(id)
  if self.replaying.contains(offset) {
    raise Refused::Cyclic(at=self.at, got=id)
  }
  self.replaying.push(offset)
  let saved = self.at
  self.at = offset
  self.replay = self.replay + 1
  saved
}

///|
/// Leave a replay and restore the cursor offset.
pub fn Reader::leave_ref(self : Reader, saved : Int32) -> Unit {
  self.at = saved
  self.replay = self.replay - 1
  let _ = self.replaying.pop()
}

///|
/// Go one level deeper, refusing messages nested past `config.depth`.
pub fn Reader::enter(self : Reader) -> Unit raise {
  self.depth = self.depth + 1
  if self.depth > self.config.depth {
    raise Refused::TooDeep(at=self.at, limit=self.config.depth)
  }
}

///|
/// Come back one level.
pub fn Reader::leave(self : Reader) -> Unit {
  self.depth = self.depth - 1
}

///|
/// Charge `n` bytes of declared payload against the graph memory budget.
pub fn Reader::spend(self : Reader, n : Int32) -> Unit raise {
  if n < 0 {
    raise Refused::TooLarge(
      at=self.at,
      limit=self.config.graph.to_int64(),
      got=n.to_int64(),
    )
  }
  self.spent = self.spent + n
  if self.spent > self.config.graph {
    raise Refused::TooLarge(
      at=self.at,
      limit=self.config.graph.to_int64(),
      got=self.spent.to_int64(),
    )
  }
}

///|
/// Refuse any trailing bytes once a message has been read.
pub fn Reader::end(self : Reader) -> Unit raise {
  if self.at < self.view.length() {
    raise Refused::Trailing(at=self.at, got=self.view.length() - self.at)
  }
}
