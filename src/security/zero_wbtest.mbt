///|
test "pkce s256 challenge and oidc metadata parsing" {
  let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
  let challenge = pkce_s256_challenge(verifier)
  assert_true(verify_pkce_s256(verifier, challenge))
  assert_false(verify_pkce_s256("wrong", challenge))
  let meta = parse_oidc_metadata({
    "issuer": "https://idp.example.com",
    "authorization_endpoint": "https://idp.example.com/auth",
    "token_endpoint": "https://idp.example.com/token",
    "jwks_uri": "https://idp.example.com/jwks",
  })
  assert_true(meta is Some(_))
}

///|
test "csrf guard blocks cross-site and mismatched double submit" {
  let guard_ = CsrfGuard::new()
  let safe_ctx = @ctx.Context::new({
    http_method: "GET",
    path: "/items",
    query_string: b"",
    headers: [],
    body: b"",
  })
  assert_true(guard_.check(safe_ctx) is None)
  let cross_ctx = @ctx.Context::new({
    http_method: "POST",
    path: "/items",
    query_string: b"",
    headers: [
      ("sec-fetch-site", "cross-site"),
      ("cookie", "csrf_token=abc123"),
      ("x-csrf-token", "abc123"),
    ],
    body: b"",
  })
  assert_eq(guard_.check(cross_ctx).map(r => r.status), Some(403))
  let ok_ctx = @ctx.Context::new({
    http_method: "POST",
    path: "/items",
    query_string: b"",
    headers: [
      ("sec-fetch-site", "same-origin"),
      ("cookie", "csrf_token=abc123"),
      ("x-csrf-token", "abc123"),
    ],
    body: b"",
  })
  assert_true(guard_.check(ok_ctx) is None)
  let bad_ctx = @ctx.Context::new({
    http_method: "POST",
    path: "/items",
    query_string: b"",
    headers: [("cookie", "csrf_token=abc123"), ("x-csrf-token", "zzz999")],
    body: b"",
  })
  assert_eq(guard_.check(bad_ctx).map(r => r.status), Some(403))
}

///|
test "encrypted session seals opens rotates and rejects tamper" {
  let k1 = Bytes::make(32, 0x11)
  let k2 = Bytes::make(32, 0x22)
  let nonce = Bytes::make(24, 0x33)
  let s1 = EncryptedSession::new([k1])
  let token = s1.seal(nonce[:], b"user=42").unwrap()
  assert_eq(s1.open(token[:]), Some(b"user=42"))
  // Key rotation: newer key k2 first, old key k1 second.
  let s2 = EncryptedSession::new([k2, k1])
  assert_eq(s2.open(token[:]), Some(b"user=42"))
  // Tamper check: flip last char.
  let last = token[token.length() - 1]
  let flipped = if last == 'A' { "B" } else { "A" }
  let tampered = token.exact_view(end=token.length() - 1).to_owned() + flipped
  assert_eq(s2.open(tampered[:]), None)
}
