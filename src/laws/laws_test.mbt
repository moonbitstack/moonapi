///|
test "moonapi formal laws" {
  assert_eq(@laws.refill_tokens(3, 5, 10), 8)
  assert_eq(@laws.refill_tokens(8, 5, 10), 10)
  assert_eq(@laws.route_priority(2, 1), 199)
  assert_eq(@laws.clamp_route_depth(-1), 0)
  assert_eq(@laws.clamp_route_depth(100), 64)
  assert_eq(@laws.clamp_route_depth(4), 4)
  assert_eq(@laws.refill_zero_preserves(5, 10), 5)
  assert_eq(@laws.refill_zero_preserves(10, 10), 10)
}
