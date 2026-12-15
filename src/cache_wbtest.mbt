///|
async test "ResponseCache hoop caches 2xx GET responses, skips POST/500, and honors TTL" {
  let now = Ref(100L)
  let hits = Ref(0)
  let fail_flag = Ref(false)
  let rc = ResponseCache::new(cap=8L, ttl_ms=500L, clock=fn() { now.val })
  let app = App::new()
  app.get(
    "/items",
    fn(ctx) {
      hits.val = hits.val + 1
      if fail_flag.val {
        text(500, "err")
      } else {
        let q = ctx.query("q").unwrap_or("all")
        text(200, q + "#" + hits.val.to_string())
      }
    },
    hoops=[rc.hoop()],
  )
  app.post(
    "/items",
    fn(_ctx) {
      hits.val = hits.val + 1
      text(201, "created#" + hits.val.to_string())
    },
    hoops=[rc.hoop()],
  )

  let r1 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"q=a",
    headers: [],
    body: b"",
  })
  let r2 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"q=a",
    headers: [],
    body: b"",
  })
  let r3 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"q=b",
    headers: [],
    body: b"",
  })
  assert_eq(r1.body, b"a#1")
  assert_eq(r2.body, b"a#1")
  assert_eq(r3.body, b"b#2")
  assert_eq(hits.val, 2)
  assert_eq(rc.stats().hit_count, 1L)

  // POST bypasses cache
  let p1 = app.handle({
    http_method: "POST",
    path: "/items",
    query_string: b"",
    headers: [],
    body: b"",
  })
  let p2 = app.handle({
    http_method: "POST",
    path: "/items",
    query_string: b"",
    headers: [],
    body: b"",
  })
  assert_eq(p1.body, b"created#3")
  assert_eq(p2.body, b"created#4")

  // 500 is never cached
  fail_flag.val = true
  let e1 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"q=err",
    headers: [],
    body: b"",
  })
  let e2 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"q=err",
    headers: [],
    body: b"",
  })
  assert_eq(e1.status, 500)
  assert_eq(e2.status, 500)
  assert_eq(hits.val, 6)

  // TTL expiration refreshes entry
  fail_flag.val = false
  now.val = 700L
  let r4 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"q=a",
    headers: [],
    body: b"",
  })
  assert_eq(r4.body, b"a#7")
  assert_eq(rc.invalidate("GET /items?q=a"), true)
  rc.invalidate_all()
  assert_eq(rc.size(), 0L)
}
