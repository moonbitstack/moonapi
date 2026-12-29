///|
/// Compress a buffered response with gzip via `@moonzip/gzip` when the client
/// advertises `Accept-Encoding: gzip` and the body meets `min_bytes`.
pub fn gzip_response(
  accept_encoding : String,
  resp : @moonasgi.Response,
  min_bytes~ : Int32 = 256,
) -> @moonasgi.Response {
  if !accept_encoding.to_lower().contains("gzip") {
    return resp
  }
  if resp.body.length() < min_bytes {
    return resp
  }
  for h in resp.headers {
    if h.0.to_lower() == "content-encoding" {
      return resp
    }
  }
  let packed = @gzip.gzip(resp.body[:])
  let headers : Array[(String, String)] = []
  for h in resp.headers {
    if h.0.to_lower() != "content-length" {
      headers.push(h)
    }
  }
  headers.push(("content-encoding", "gzip"))
  headers.push(("vary", "Accept-Encoding"))
  headers.push(("content-length", packed.length().to_string()))
  @moonasgi.Response::new(resp.status, headers, packed)
}

///|
/// Route-level gzip compression hoop for buffered responses.
pub fn compress_hoop(min_bytes~ : Int32 = 256) -> @route.Hoop {
  async fn(
    ctx : @ctx.Context,
    next : async (@ctx.Context) -> @route.Reply,
  ) -> @route.Reply {
    let accept = ctx.scope.get_header("accept-encoding").unwrap_or("")
    match next(ctx) {
      Buffered(resp) => Buffered(gzip_response(accept, resp, min_bytes~))
      streamed => streamed
    }
  }
}
