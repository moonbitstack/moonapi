// RFC 9725 WHIP/WHEP router tests over standalone Router::to_asgi.

///|
fn sample_offer() -> Bytes {
  @utf8.encode(
    "v=0\r\no=- 1 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nc=IN IP4 0.0.0.0\r\na=rtpmap:111 opus/48000/2\r\n",
  )
}

///|
fn header_val(headers : Array[(String, String)], name : String) -> String? {
  let want = name.to_lower()
  for pair in headers {
    if pair.0.to_lower() == want {
      return Some(pair.1)
    }
  }
  None
}

///|
async test "whip_router handles WHIP POST, trickle PATCH, DELETE, WHEP POST, and OPTIONS" {
  let server = @whip.SignalingServer::new((_id, offer, _kind) => offer)
  let router = whip_router(
    server,
    whip_path="/ingest",
    whep_path="/egress",
    resource_prefix="/rtc/sessions",
  )
  let client = @testing.Client::new(router.to_asgi())

  // OPTIONS advertises trickle-ICE patch media type.
  let opt = client.request(http_method="OPTIONS", path="/ingest")
  assert_eq(opt.status, 204)
  assert_eq(
    header_val(opt.headers, "accept-patch"),
    Some("application/trickle-ice-sdpfrag"),
  )

  // POST WHIP offer -> 201 + rewritten Location + ETag + SDP answer.
  let created = client.request(
    http_method="POST",
    path="/ingest",
    headers=[("content-type", "application/sdp")],
    body=sample_offer(),
  )
  assert_eq(created.status, 201)
  let loc = header_val(created.headers, "location").unwrap()
  assert_eq(loc, "/rtc/sessions/s1")
  assert_eq(header_val(created.headers, "etag"), Some("\"v1-s1\""))
  assert_true(@utf8.decode_lossy(created.body).contains("v=0"))

  // PATCH trickle-ICE fragment advances ETag.
  let patched = client.request(
    http_method="PATCH",
    path=loc,
    headers=[("content-type", "application/trickle-ice-sdpfrag")],
    body=b"a=candidate:1 1 UDP 2122252543 192.0.2.1 5000 typ host\r\n",
  )
  assert_eq(patched.status, 204)
  assert_eq(header_val(patched.headers, "etag"), Some("\"v2-s1\""))
  assert_eq(server.resources.get("s1").unwrap().ice_fragments.length(), 1)

  // DELETE tears down the session; subsequent DELETE returns 404.
  let del = client.request(http_method="DELETE", path=loc)
  assert_eq(del.status, 200)
  let del_again = client.request(http_method="DELETE", path=loc)
  assert_eq(del_again.status, 404)

  // Invalid SDP offer returns 400.
  let bad = client.request(
    http_method="POST",
    path="/egress",
    headers=[("content-type", "application/sdp")],
    body=b"not-valid-sdp",
  )
  assert_eq(bad.status, 400)

  // Valid WHEP offer creates s2 under custom resource prefix.
  let whep = client.request(
    http_method="POST",
    path="/egress",
    headers=[("content-type", "application/sdp")],
    body=sample_offer(),
  )
  assert_eq(whep.status, 201)
  assert_eq(header_val(whep.headers, "location"), Some("/rtc/sessions/s2"))
}
