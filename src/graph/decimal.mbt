// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn pow2(n : Int32) -> Double {
  let mut out = 1.0
  let mut i = 0
  let steps = if n < 0 { -n } else { n }
  while i < steps {
    out = if n < 0 { out / 2.0 } else { out * 2.0 }
    i = i + 1
  }
  out
}

///|
/// Convert IEEE 754 binary16 bits to `Double`.
pub fn half(bits : Int32) -> Double {
  let sign = if bits >> 15 == 1 { -1.0 } else { 1.0 }
  let exponent = (bits >> 10) & 0x1F
  let mantissa = (bits & 0x3FF).to_double()
  if exponent == 0 {
    sign * (mantissa / 1024.0) * pow2(-14)
  } else if exponent == 31 {
    if mantissa == 0.0 {
      sign * 1.0 / 0.0
    } else {
      0.0 / 0.0
    }
  } else {
    sign * (1.0 + mantissa / 1024.0) * pow2(exponent - 15)
  }
}

///|
/// Convert bfloat16 bits to `Double`.
pub fn bfloat(bits : Int32) -> Double {
  let sign = if bits >> 15 == 1 { -1.0 } else { 1.0 }
  let exponent = (bits >> 7) & 0xFF
  let mantissa = (bits & 0x7F).to_double()
  if exponent == 0 {
    sign * (mantissa / 128.0) * pow2(-126)
  } else if exponent == 255 {
    if mantissa == 0.0 {
      sign * 1.0 / 0.0
    } else {
      0.0 / 0.0
    }
  } else {
    sign * (1.0 + mantissa / 128.0) * pow2(exponent - 127)
  }
}

///|
fn write_decimal(
  w : @wire.Writer,
  scale : Int32,
  unscaled : @bigint.BigInt,
) -> Unit raise {
  if scale < -10_000 || scale > 10_000 {
    raise @wire.Refused::TooLarge(
      at=w.length(),
      limit=10_000L,
      got=scale.to_int64(),
    )
  }
  w.write_var_i32(scale)
  let small = unscaled.compare_int64(-4_611_686_018_427_387_904L) >= 0 &&
    unscaled.compare_int64(4_611_686_018_427_387_903L) <= 0
  if small {
    w.write_var_u64(@leb128.zigzag(unscaled.to_int64()) << 1)
  } else {
    let negative = unscaled.compare_int(0) < 0
    let magnitude = if negative { unscaled.neg() } else { unscaled }
    let bytes = magnitude.to_octets()
    if bytes.length() > 10_000 {
      raise @wire.Refused::TooLarge(
        at=w.length(),
        limit=10_000L,
        got=bytes.length().to_int64(),
      )
    }
    let sign = if negative { 1 } else { 0 }
    let meta = ((bytes.length() << 1) | sign).reinterpret_as_uint().to_uint64()
    w.write_var_u64((meta << 1) | 1UL)
    w.write_bytes(bytes)
  }
}

///|
fn read_decimal(r : @wire.Reader) -> Value raise {
  let scale = r.read_var_i32()
  if scale < -10_000 || scale > 10_000 {
    raise @wire.Refused::TooLarge(
      at=r.offset(),
      limit=10_000L,
      got=scale.to_int64(),
    )
  }
  let header = r.read_var_u64()
  if (header & 1UL) == 0UL {
    Decimal(scale, @bigint.BigInt::from_int64(@leb128.unzigzag(header >> 1)))
  } else {
    let meta = (header >> 1).to_int()
    let sign = meta & 1
    let len = meta >> 1
    if len == 0 {
      raise @wire.Refused::BadEncoding(at=r.offset(), got=meta)
    }
    if len > 10_000 {
      raise @wire.Refused::TooLarge(
        at=r.offset(),
        limit=10_000L,
        got=len.to_int64(),
      )
    }
    let bytes = r.read_bytes(len)
    let magnitude = @bigint.BigInt::from_octets(bytes[:])
    Decimal(scale, if sign == 1 { magnitude.neg() } else { magnitude })
  }
}
