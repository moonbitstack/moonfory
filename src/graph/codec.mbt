// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A value that knows how to encode itself after the type ID and decode itself
/// from the wire type ID.
pub(open) trait Codec {
  /// The wire type ID that begins a value of this type.
  fn ty(Self) -> @wire.TypeId
  /// Write everything after the type ID.
  fn write_data(Self, @wire.Writer) -> Unit raise
  /// Read everything after the type ID back.
  fn read_data(@wire.Reader, ty : @wire.TypeId) -> Self raise
}

///|
/// Write a value as a complete message: root ref flag, type ID, and body.
pub fn[T : Codec] write_message(w : @wire.Writer, value : T) -> Unit raise {
  let ty = value.ty()
  if ty == @wire.TypeId::NoneType {
    w.write_byte(0xFD)
    return
  }
  if w.config.track_ref {
    let _ = w.write_tracked(@wire.root_key)
  } else {
    w.write_byte(0xFF)
  }
  w.write_type_id(ty)
  value.write_data(w)
}

///|
/// Read one complete message: root ref flag, type ID, and body.
pub fn[T : Codec] read_message(r : @wire.Reader) -> T raise {
  match r.read_ref_flag() {
    Null => T::read_data(r, @wire.TypeId::NoneType)
    Ref(id~) => raise @wire.Refused::BadEncoding(at=r.offset(), got=id)
    NotNull | RefValue(_) => {
      let ty = r.read_type_id()
      T::read_data(r, ty)
    }
  }
}

///|
/// Encode one value as a complete xlang message.
pub fn[T : Codec] dumps(
  value : T,
  config? : @wire.Config,
  xlang? : Bool,
  track_ref? : Bool,
  check_string? : Bool,
  depth? : Int32,
  fields? : Int32,
  graph? : Int32,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[@wire.Config],
) -> Bytes raise {
  let w = @wire.Writer::new(
    config=@wire.resolve(
      config, xlang, track_ref, check_string, depth, fields, graph, wins, clash,
    ),
  )
  w.write_head()
  write_message(w, value)
  w.bytes()
}

///|
/// Encode one value as a complete xlang message into an existing buffer.
pub fn[T : Codec] dump(
  value : T,
  buffer : Buffer,
  config? : @wire.Config,
  xlang? : Bool,
  track_ref? : Bool,
  check_string? : Bool,
  depth? : Int32,
  fields? : Int32,
  graph? : Int32,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[@wire.Config],
) -> Unit raise {
  let w = @wire.Writer::new(
    config=@wire.resolve(
      config, xlang, track_ref, check_string, depth, fields, graph, wins, clash,
    ),
    buffer~,
  )
  w.write_head()
  write_message(w, value)
}

///|
/// Decode one complete xlang message from `bytes`, verifying no trailing bytes.
#callsite(autofill(loc))
pub fn[T : Codec] loads(
  bytes : BytesView,
  schemas~ : Array[@meta.StructMeta] = [],
  config? : @wire.Config,
  xlang? : Bool,
  track_ref? : Bool,
  check_string? : Bool,
  depth? : Int32,
  fields? : Int32,
  graph? : Int32,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[@wire.Config],
  loc~ : SourceLoc,
) -> T raise {
  ignore(loc)
  let r = @wire.Reader::new(
    bytes,
    config=@wire.resolve(
      config, xlang, track_ref, check_string, depth, fields, graph, wins, clash,
    ),
  )
  set_active_schemas(schemas)
  r.read_head()
  let value : T = read_message(r)
  r.end()
  value
}

///|
/// Decode the next message from an existing `Reader`.
#callsite(autofill(loc))
pub fn[T : Codec] load(reader : @wire.Reader, loc~ : SourceLoc) -> T raise {
  ignore(loc)
  read_message(reader)
}
