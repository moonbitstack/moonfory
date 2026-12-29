// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// In-stream `MetaShare` descriptor table for `CompatibleStruct` and
/// `NamedCompatibleStruct` schema evolution.
pub struct MetaContext {
  defs : Array[StructMeta]
  by_hash : Map[Int32, Int32]
  strings : @wire.MetaStringTable
}

///|
/// Create an empty `MetaContext`.
pub fn MetaContext::new() -> MetaContext {
  { defs: [], by_hash: Map([]), strings: @wire.MetaStringTable::new(), }
}

///|
/// Number of distinct struct definitions shared in this stream.
pub fn MetaContext::length(self : MetaContext) -> Int32 {
  self.defs.length()
}

///|
/// Look up a shared `StructMeta` by its stream index.
pub fn MetaContext::get(self : MetaContext, id : Int32) -> StructMeta? {
  if id >= 0 && id < self.defs.length() {
    Some(self.defs[id])
  } else {
    None
  }
}

///|
/// Write a `StructMeta` descriptor header using `MetaShare`: tag `0` + full
/// compact descriptor on first sight, tag `1` + stream id on subsequent sends.
pub fn MetaContext::write_meta(
  self : MetaContext,
  w : @wire.Writer,
  meta : StructMeta,
) -> Unit {
  let h = meta.hash()
  match self.by_hash.get(h) {
    Some(id) => {
      w.write_byte(1)
      w.write_var_u32(id.reinterpret_as_uint())
    }
    None => {
      let id = self.defs.length()
      self.defs.push(meta)
      self.by_hash.set(h, id)
      w.write_byte(0)
      w.write_var_u32(meta.user().reinterpret_as_uint())
      w.write_i32(h)
      self.strings.write(w, meta.name())
      let ordered = meta.ordered()
      w.write_var_u32(ordered.length().reinterpret_as_uint())
      for f in ordered {
        self.strings.write(w, f.name())
        w.write_type_id(f.ty)
        let flags = (if f.nullable() { 1 } else { 0 }) |
          (if f.track_ref { 2 } else { 0 })
        w.write_byte(flags)
        match f.tag {
          Some(t) => {
            w.write_byte(1)
            w.write_var_i32(t)
          }
          None => w.write_byte(0)
        }
      }
    }
  }
}

///|
/// Read a `MetaShare` descriptor header into this context.
pub fn MetaContext::read_meta(
  self : MetaContext,
  r : @wire.Reader,
) -> StructMeta raise {
  let at = r.offset()
  let tag = r.read_byte()
  if tag == 1 {
    let id = r.read_var_u32().reinterpret_as_int()
    match self.get(id) {
      Some(m) => m
      None => raise @wire.Refused::BadRef(at~, got=id)
    }
  } else if tag == 0 {
    let user = r.read_var_u32().reinterpret_as_int()
    let _hash = r.read_i32()
    let name = self.strings.read(r)
    let count = r.read_var_u32().reinterpret_as_int()
    if count > r.config.fields {
      raise @wire.Refused::TooLarge(
        at=r.offset(),
        limit=r.config.fields.to_int64(),
        got=count.to_int64(),
      )
    }
    let fields : Array[FieldMeta] = []
    for _ in 0..<count {
      let fname = self.strings.read(r)
      let fty = r.read_type_id()
      let flags = r.read_byte()
      let nullable = (flags & 1) != 0
      let track_ref = (flags & 2) != 0
      let has_tag = r.read_byte() != 0
      let ftag : Int32? = if has_tag { Some(r.read_var_i32()) } else { None }
      fields.push(FieldMeta::new(fname, fty, tag?=ftag, nullable~, track_ref~))
    }
    let meta = StructMeta::new(name, user, fields)
    let id = self.defs.length()
    self.defs.push(meta)
    self.by_hash.set(meta.hash(), id)
    meta
  } else {
    raise @wire.Refused::BadEncoding(at~, got=tag)
  }
}

///|
/// Skip a wire value of known `TypeId` during compatible schema evolution.
pub fn skip_wire_value(r : @wire.Reader, ty : @wire.TypeId) -> Unit raise {
  match ty {
    NoneType => ()
    Bool | Int8 | UInt8 | Float8 => ignore(r.read_byte())
    Int16 | UInt16 | Float16 | BFloat16 => ignore(r.read_u16())
    Int32 | UInt32 | Float32 => ignore(r.read_u32())
    Int64 | UInt64 | Float64 => ignore(r.read_u64())
    VarInt32 | VarUInt32 | VarInt64 | VarUInt64 | Date =>
      ignore(r.read_var_u64())
    TaggedInt64 => ignore(r.read_tagged_i64())
    TaggedUInt64 => ignore(r.read_tagged_u64())
    Timestamp => {
      ignore(r.read_i64())
      ignore(r.read_u32())
    }
    Duration => {
      ignore(r.read_var_i64())
      ignore(r.read_i32())
    }
    String => ignore(r.read_string())
    Binary => ignore(r.read_binary())
    Enum => {
      ignore(r.read_var_u32())
      ignore(r.read_var_u32())
    }
    Decimal => {
      ignore(r.read_var_i32())
      let h = r.read_var_u64()
      if (h & 1UL) != 0UL {
        let len = (h >> 1).to_int() >> 1
        ignore(r.read_bytes(len))
      }
    }
    _ =>
      if ty.is_dense() {
        let len = r.read_var_u32().reinterpret_as_int()
        r.spend(len)
        ignore(r.read_bytes(len))
      } else {
        raise @wire.Refused::Unsupported(kind="skip type \{ty.code()}")
      }
  }
}

///|
/// Reconcile a wire schema (`remote`) against a target schema (`local`),
/// returning `(wire_index, local_index)` matched pairs in remote wire order,
/// plus indices of local fields missing from remote.
pub fn match_schemas(
  remote : StructMeta,
  local_schema : StructMeta,
) -> (Array[(Int32, Int32?)], Array[Int32]) {
  let rem_fields = remote.ordered()
  let loc_fields = local_schema.fields()
  let pairs : Array[(Int32, Int32?)] = []
  let matched_local : Array[Bool] = Array::make(loc_fields.length(), false)
  for ri in 0..<rem_fields.length() {
    let rf = rem_fields[ri]
    let mut found : Int32? = None
    for li in 0..<loc_fields.length() {
      let lf = loc_fields[li]
      if rf.name() == lf.name() {
        found = Some(li)
        matched_local[li] = true
        break
      }
    }
    pairs.push((ri, found))
  }
  let missing : Array[Int32] = []
  for li in 0..<loc_fields.length() {
    if !matched_local[li] {
      missing.push(li)
    }
  }
  (pairs, missing)
}

///|
/// Default JSON value declared on a `@moonmodel.Field` for missing-field backfill.
pub fn default_of_field(meta : FieldMeta) -> Json? {
  meta.desc.default
}
