///|
test "parse_int rejects int32 overflow and accepts bounds" {
  assert_eq(parse_int("2147483647"), 2147483647)
  assert_eq(parse_int("-2147483648"), -2147483648)
  let mut over = false
  let _ = parse_int("2147483648") catch {
    Refused(_) => {
      over = true
      0
    }
  }
  assert_true(over)
  let mut under = false
  let _ = parse_int("-2147483649") catch {
    Refused(_) => {
      under = true
      0
    }
  }
  assert_true(under)
}
