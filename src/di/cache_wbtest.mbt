///|
async test "CachedResolver coalesces loads, evicts LRU, and respects TTL" {
  let now = Ref(1000L)
  let loads = Ref(0)
  let resolver : CachedResolver[String] = CachedResolver::new(
    cap=2L,
    ttl_ms=500L,
    clock=fn() { now.val },
  )

  let v1 = resolver.resolve("cfg", fn() {
    loads.val = loads.val + 1
    "v1"
  })
  let v2 = resolver.resolve("cfg", fn() {
    loads.val = loads.val + 1
    "v2"
  })
  assert_eq(v1, "v1")
  assert_eq(v2, "v1")
  assert_eq(loads.val, 1)
  assert_eq(resolver.stats().hit_count, 1L)
  assert_eq(resolver.stats().miss_count, 1L)

  now.val = 1600L
  let v3 = resolver.resolve("cfg", fn() {
    loads.val = loads.val + 1
    "v3"
  })
  assert_eq(v3, "v3")
  assert_eq(loads.val, 2)

  ignore(resolver.resolve("a", fn() { "A" }))
  ignore(resolver.resolve("b", fn() { "B" }))
  assert_eq(resolver.size(), 2L)
  assert_eq(resolver.invalidate("b"), true)
  assert_eq(resolver.size(), 1L)
  resolver.invalidate_all()
  assert_eq(resolver.size(), 0L)
}
