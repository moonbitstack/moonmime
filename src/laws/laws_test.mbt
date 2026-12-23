///|
test "moonmime formal laws" {
  assert_eq(@laws.clamp_part_limit(0), 1)
  assert_eq(@laws.clamp_part_limit(2048), 1024)
  assert_eq(@laws.clamp_part_limit(32), 32)
  assert_eq(@laws.remaining_body_bytes(24, 100), 76)
  assert_true(@laws.valid_boundary_len(40))
}
