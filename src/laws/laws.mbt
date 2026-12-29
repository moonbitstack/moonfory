// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Clamp a Fory object-graph reference depth to `[0, 512]`.
pub fn clamp_ref_depth(
  depth : Int32,
) -> Int32 where {
  proof_ensure: r => valid_ref_depth(r),
} {
  if depth < 0 {
    0
  } else if depth > 512 {
    512
  } else {
    depth
  }
}

///|
/// Compute the remaining frame bytes from cursor `pos` to frame `len`.
pub fn remaining_frame_bytes(
  pos : Int32,
  len : Int32,
) -> Int32 where {
  proof_require: pos >= 0 && len >= 0 && pos <= len,
  proof_ensure: r => r >= 0 && pos + r == len,
} {
  len - pos
}

///|
/// Verify that a Fory type tag fits in a single unsigned byte `[0, 255]`.
pub fn valid_type_tag(
  tag : Int32,
) -> Bool where {
  proof_require: tag >= 0 && tag <= 255,
  proof_ensure: r => r,
} {
  tag >= 0 && tag <= 255
}

///|
/// Row null-bitmap byte size `((n + 63) / 64) * 8` is 8-byte aligned and covers `n` bits.
pub fn row_bitmap_bytes(
  n : Int32,
) -> Int32 where {
  proof_require: n >= 0 && n <= 1_000_000,
  proof_ensure: r => row_bitmap_aligned(n, r),
} {
  (n + 63) / 64 * 8
}

///|
/// Variable-length row slot offset and size stay within `[base, total]`.
pub fn slot_in_bounds(
  base : Int32,
  off : Int32,
  sz : Int32,
  total : Int32,
) -> Bool where {
  proof_require: base >= 0 && off >= base && sz >= 0 && off <= total - sz,
  proof_ensure: r => r && var_slot_in_bounds(base, off, sz, total),
} {
  off >= base && sz >= 0 && off <= total - sz
}

///|
/// Field ordering priority key satisfies antisymmetry: `cmp(a, b) == -cmp(b, a)`.
pub fn field_order_antisym(
  ga : Int32,
  gb : Int32,
) -> Bool where {
  proof_require: ga >= 0 && ga <= 2 && gb >= 0 && gb <= 2,
  proof_ensure: r => r,
} {
  ga - gb == -(gb - ga)
}

///|
/// Field ordering priority group satisfies transitivity.
pub fn field_order_trans(
  ga : Int32,
  gb : Int32,
  gc : Int32,
) -> Bool where {
  proof_require: ga >= 0 &&
  ga <= 2 &&
  gb >= 0 &&
  gb <= 2 &&
  gc >= 0 &&
  gc <= 2 &&
  ga < gb &&
  gb < gc,
  proof_ensure: r => r,
} {
  ga < gb && gb < gc && ga < gc
}

///|
/// A `RefFlag::Ref` lookup index is strictly within `[0, refs_len)`.
pub fn ref_slot_valid(
  id : Int32,
  refs_len : Int32,
) -> Bool where {
  proof_require: refs_len >= 0 && id >= 0 && id < refs_len,
  proof_ensure: r => r && ref_index_valid(id, refs_len),
} {
  id >= 0 && id < refs_len
}
