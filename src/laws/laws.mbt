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
