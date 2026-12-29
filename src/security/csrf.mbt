///|
/// CSRF guard combining OWASP Fetch Metadata (`Sec-Fetch-Site`) checks with
/// constant-time double-submit cookie/header verification.
pub struct CsrfGuard {
  cookie_name : String
  header_name : String
}

///|
pub fn CsrfGuard::new(
  cookie_name~ : String = "csrf_token",
  header_name~ : String = "x-csrf-token",
) -> CsrfGuard {
  { cookie_name, header_name, }
}

///|
/// Constant-time string comparison for CSRF token verification.
fn ct_eq(a : String, b : String) -> Bool {
  let ab = @utf8.encode(a)
  let bb = @utf8.encode(b)
  if ab.length() != bb.length() {
    return false
  }
  let mut diff : Byte = 0
  for i in 0..<ab.length() {
    diff = diff | (ab[i] ^ bb[i])
  }
  diff == 0
}

///|
/// Check whether the request passes CSRF verification.
/// Safe methods (`GET`, `HEAD`, `OPTIONS`, `TRACE`) are exempt.
pub fn CsrfGuard::check(
  self : CsrfGuard,
  ctx : @ctx.Context,
) -> @moonasgi.Response? {
  let m = ctx.request.http_method
  if m is ("GET" | "HEAD" | "OPTIONS" | "TRACE") {
    return None
  }
  if ctx.scope.get_header("sec-fetch-site") is Some(site) {
    let s = site.to_lower()
    if s == "cross-site" {
      return Some(@status.json(403, { "detail": "Cross-site request blocked" }))
    }
  }
  let cookie = match ctx.cookie(self.cookie_name) {
    Some(v) if !v.is_empty() => v
    _ => return Some(@status.json(403, { "detail": "Missing CSRF cookie" }))
  }
  let hdr = match ctx.scope.get_header(self.header_name) {
    Some(v) if !v.is_empty() => v
    _ => return Some(@status.json(403, { "detail": "Missing CSRF header" }))
  }
  if !ct_eq(cookie, hdr) {
    return Some(@status.json(403, { "detail": "CSRF token mismatch" }))
  }
  None
}

///|
/// Compute a session-bound HMAC-SHA256 CSRF token.
pub fn CsrfGuard::sign(
  _self : CsrfGuard,
  secret : BytesView,
  session_id : String,
) -> String {
  let mac = @hmac.mac(secret, @utf8.encode(session_id), () => {
    @sha2.Hasher::new()
  })
  @base64.encode(mac[:], kind=Url, padding=false)
}
