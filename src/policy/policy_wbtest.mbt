///|
test "gzip response compresses eligible payload" {
  let big = Bytes::make(512, 0x61)
  let resp = @moonasgi.Response::new(200, [("content-type", "text/plain")], big)
  let zipped = gzip_response("gzip, deflate", resp)
  assert_true(zipped.body.length() < big.length())
  assert_eq(
    zipped.headers
    .iter()
    .find_first(h => h.0 == "content-encoding")
    .map(h => h.1),
    Some("gzip"),
  )
}

///|
test "classify status maps to moonward error class" {
  assert_eq(classify_status(422), @moonward.Refused)
  assert_eq(classify_status(429), @moonward.Exceeded)
  assert_eq(classify_status(503), @moonward.Broken)
}

///|
async test "idempotency hoop replays match and rejects body mismatch" {
  let store = MemoryIdempotencyStore::new()
  let hoop = idempotency_hoop(store)
  let calls = Ref(0)
  let handler : async (@ctx.Context) -> @route.Reply = _c => {
    calls.val += 1
    @route.Reply::Buffered(
      @status.json(201, { "call": Json(calls.val.to_double()) }),
    )
  }
  let ctx1 = @ctx.Context::new({
    http_method: "POST",
    path: "/orders",
    query_string: b"",
    headers: [("idempotency-key", "k1")],
    body: b"{\"amount\":10}",
  })
  let r1 = hoop(ctx1, handler)
  assert_true(r1 is Buffered(_))
  assert_eq(calls.val, 1)
  // Replay with same key and body: handler not invoked again.
  let r2 = hoop(ctx1, handler)
  assert_true(r2 is Buffered(_))
  assert_eq(calls.val, 1)
  // Same key with different body: 422.
  let ctx_bad = @ctx.Context::new({
    http_method: "POST",
    path: "/orders",
    query_string: b"",
    headers: [("idempotency-key", "k1")],
    body: b"{\"amount\":99}",
  })
  match hoop(ctx_bad, handler) {
    Buffered(resp) => assert_eq(resp.status, 422)
    Streamed(_) => fail("expected buffered 422")
  }
}
