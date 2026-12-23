///|
test "moonfory formal laws" {
  assert_eq(@laws.clamp_ref_depth(-1), 0)
  assert_eq(@laws.clamp_ref_depth(999), 512)
  assert_eq(@laws.clamp_ref_depth(64), 64)
  assert_eq(@laws.remaining_frame_bytes(12, 80), 68)
  assert_true(@laws.valid_type_tag(100))
}
