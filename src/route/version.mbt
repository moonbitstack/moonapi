///|
/// Build a versioned route prefix such as `/v1` or `/v2`.
pub fn version_prefix(version : Int32) -> String {
  "/v\{version}"
}

///|
/// Match an HTTP `Host` header against a host pattern (supports leading `*.` wildcard).
pub fn match_host(pattern : String, host_header : String) -> Bool {
  let host = host_header.split(":").next().unwrap_or("").to_lower()
  let pat = pattern.to_lower()
  if pat == "*" {
    return true
  }
  if pat.has_prefix("*.") {
    let suffix = pat.exact_view(start=1)
    return host.has_suffix(suffix) && host.length() > suffix.length()
  }
  host == pat
}

///|
/// Extract an API version number from `Accept-Version` header or `/v{n}/...` path prefix.
pub fn extract_api_version(path : String, accept_version : String?) -> Int32? {
  if accept_version is Some(raw) {
    let trimmed = raw.trim().to_owned()
    if !trimmed.is_empty() && trimmed.iter().all(c => c >= '0' && c <= '9') {
      return Some(parse_uint(trimmed))
    }
  }
  let segs = segments(path)
  if segs is [first, ..] && first.has_prefix("v") && first.length() > 1 {
    let digits = first.exact_view(start=1).to_owned()
    if digits.iter().all(c => c >= '0' && c <= '9') {
      return Some(parse_uint(digits))
    }
  }
  None
}

///|
fn parse_uint(s : String) -> Int32 {
  let mut acc = 0
  for c in s {
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  acc
}

///|
/// Reverse-resolve a named route on `Router` with optional parameter substitution.
pub fn Router::url_for(
  self : Router,
  name : String,
  params~ : Map[String, String] = {},
) -> String? {
  for r in self.routes {
    if r.name == name {
      return r.pattern.fill(params)
    }
  }
  for w in self.ws_routes {
    if w.name == name {
      return w.pattern.fill(params)
    }
  }
  None
}
