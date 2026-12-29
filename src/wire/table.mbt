// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// In-stream deduplication table for repeated `MetaString` values.
pub struct MetaStringTable {
  strings : Array[MetaString]
  index : Map[String, Int32]
}

///|
/// Create an empty meta-string deduplication table.
pub fn MetaStringTable::new() -> MetaStringTable {
  { strings: [], index: Map([]), }
}

///|
/// Number of distinct meta strings recorded in this table.
pub fn MetaStringTable::length(self : MetaStringTable) -> Int32 {
  self.strings.length()
}

///|
/// Intern a string and return `(id, is_new)`.
pub fn MetaStringTable::intern(
  self : MetaStringTable,
  text : String,
) -> (Int32, Bool) {
  match self.index.get(text) {
    Some(id) => (id, false)
    None => {
      let id = self.strings.length()
      let ms = MetaString::encode(text)
      self.strings.push(ms)
      self.index.set(text, id)
      (id, true)
    }
  }
}

///|
/// Look up a previously recorded meta string by its stream id.
pub fn MetaStringTable::get(self : MetaStringTable, id : Int32) -> MetaString? {
  if id >= 0 && id < self.strings.length() {
    Some(self.strings[id])
  } else {
    None
  }
}

///|
/// Write a meta string using table deduplication: tag `0` + inline frame on
/// first sight, tag `1` + id on repeats.
pub fn MetaStringTable::write(
  self : MetaStringTable,
  w : Writer,
  text : String,
) -> Unit {
  let (id, is_new) = self.intern(text)
  if is_new {
    w.write_byte(0)
    w.write_meta_string(self.strings[id])
  } else {
    w.write_byte(1)
    w.write_var_u32(id.reinterpret_as_uint())
  }
}

///|
/// Read a deduplicated meta string into this table.
pub fn MetaStringTable::read(
  self : MetaStringTable,
  r : Reader,
) -> String raise {
  let at = r.offset()
  let tag = r.read_byte()
  if tag == 0 {
    let ms = r.read_meta_string()
    let id = self.strings.length()
    self.strings.push(ms)
    self.index.set(ms.text, id)
    ms.text
  } else if tag == 1 {
    let id = r.read_var_u32().reinterpret_as_int()
    match self.get(id) {
      Some(ms) => ms.text
      None => raise Refused::BadRef(at~, got=id)
    }
  } else {
    raise Refused::BadEncoding(at~, got=tag)
  }
}
