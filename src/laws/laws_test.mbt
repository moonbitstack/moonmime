///|
test "moonmime formal laws" {
  assert_eq(@laws.clamp_part_limit(0), 1)
  assert_eq(@laws.clamp_part_limit(2048), 1024)
  assert_eq(@laws.clamp_part_limit(32), 32)
  assert_eq(@laws.remaining_body_bytes(24, 100), 76)
  assert_true(@laws.valid_boundary_len(40))
  assert_eq(@laws.holdback_bound(12), 15)
  assert_eq(@laws.total_budget_conserved(100, 24, 256), 124)
  assert_true(@laws.quality_order_transitive(900, 500, 100))
}
