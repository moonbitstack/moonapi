// RFC 9725 WHIP (WebRTC-HTTP Ingestion Protocol) and WHEP (WebRTC-HTTP Egress
// Protocol) typed router adapter bridging `moonrtc/whip` into `moonapi/route`.

///|
fn normalize_prefix(p : String) -> String {
  if p.length() > 1 && p.has_suffix("/") {
    p.trim_end(chars="/").to_owned()
  } else {
    p
  }
}

///|
fn rewrite_location(
  resp : @moonasgi.Response,
  resource_prefix : String,
) -> @moonasgi.Response {
  let prefix = normalize_prefix(resource_prefix)
  let out : Array[(String, String)] = []
  for pair in resp.headers {
    let (k, v) = pair
    if k.to_lower() == "location" {
      let id = if v.has_prefix("/whip/") {
        Some(v[6:].to_owned())
      } else if v.has_prefix("/whep/") {
        Some(v[6:].to_owned())
      } else {
        None
      }
      match id {
        Some(sid) => out.push((k, prefix + "/" + sid))
        None => out.push((k, v))
      }
    } else {
      out.push((k, v))
    }
  }
  @moonasgi.Response::new(resp.status, out, resp.body)
}

///|
fn delegate_signal(
  server : @whip.SignalingServer,
  req : @moonasgi.Request,
  internal_path : String,
  resource_prefix : String,
) -> @moonasgi.Response {
  let forwarded : @moonasgi.Request = {
    http_method: req.http_method,
    path: internal_path,
    query_string: req.query_string,
    headers: req.headers,
    body: req.body,
  }
  rewrite_location(server.handle(forwarded), resource_prefix)
}

///|
/// Build a `@route.Router` serving RFC 9725 WHIP (`POST whip_path`), WHEP
/// (`POST whep_path`), Trickle-ICE (`PATCH {resource_prefix}/{id}`), session
/// teardown (`DELETE {resource_prefix}/{id}`), and CORS/capability `OPTIONS`
/// endpoints with OpenAPI 3.1 metadata.
pub fn whip_router(
  server : @whip.SignalingServer,
  whip_path~ : String = "/whip",
  whep_path~ : String = "/whep",
  resource_prefix~ : String = "/resource",
) -> @route.Router {
  let router = @route.Router::new()
  let rp = normalize_prefix(resource_prefix)
  let res_pattern = rp + "/{id}"
  let tags = ["webrtc"]
  let sdp_responses = [
    @endpoint.ResponseSpec::new(201, description="SDP answer created"),
    @endpoint.ResponseSpec::new(400, description="Invalid SDP offer"),
  ]
  let ice_responses = [
    @endpoint.ResponseSpec::new(
      204,
      description="Trickle ICE fragment accepted",
    ),
    @endpoint.ResponseSpec::new(404, description="Session not found"),
  ]
  let delete_responses = [
    @endpoint.ResponseSpec::new(200, description="Session terminated"),
    @endpoint.ResponseSpec::new(404, description="Session not found"),
  ]
  let options_responses = [
    @endpoint.ResponseSpec::new(
      204,
      description="WHIP/WHEP capabilities and CORS headers",
    ),
  ]

  router.post(
    whip_path,
    ctx => delegate_signal(server, ctx.request, "/whip", rp),
    summary="WHIP SDP offer ingest",
    description="Create a WebRTC ingestion session from an SDP offer (RFC 9725).",
    tags~,
    status_code=201,
    responses=sdp_responses,
  )
  router.options(
    whip_path,
    ctx => {
      let resp = delegate_signal(server, ctx.request, "/whip", rp)
      let headers = resp.headers.copy()
      headers.push(("accept-patch", "application/trickle-ice-sdpfrag"))
      @moonasgi.Response::new(resp.status, headers, resp.body)
    },
    summary="WHIP endpoint capabilities",
    tags~,
    status_code=204,
    responses=options_responses,
  )

  router.post(
    whep_path,
    ctx => delegate_signal(server, ctx.request, "/whep", rp),
    summary="WHEP SDP offer egress",
    description="Create a WebRTC egress session from an SDP offer.",
    tags~,
    status_code=201,
    responses=sdp_responses,
  )
  router.options(
    whep_path,
    ctx => {
      let resp = delegate_signal(server, ctx.request, "/whep", rp)
      let headers = resp.headers.copy()
      headers.push(("accept-patch", "application/trickle-ice-sdpfrag"))
      @moonasgi.Response::new(resp.status, headers, resp.body)
    },
    summary="WHEP endpoint capabilities",
    tags~,
    status_code=204,
    responses=options_responses,
  )

  router.patch(
    res_pattern,
    ctx => {
      let id = ctx.param("id").unwrap_or("")
      delegate_signal(server, ctx.request, "/whip/" + id, rp)
    },
    summary="Trickle ICE fragment",
    description="Append an RFC 8840 trickle-ICE SDP fragment to an active session.",
    tags~,
    status_code=204,
    responses=ice_responses,
  )
  router.delete(
    res_pattern,
    ctx => {
      let id = ctx.param("id").unwrap_or("")
      delegate_signal(server, ctx.request, "/whip/" + id, rp)
    },
    summary="Terminate WebRTC session",
    description="Delete an active WHIP or WHEP session resource.",
    tags~,
    status_code=200,
    responses=delete_responses,
  )
  router.options(
    res_pattern,
    ctx => {
      let id = ctx.param("id").unwrap_or("")
      let resp = delegate_signal(server, ctx.request, "/whip/" + id, rp)
      let headers = resp.headers.copy()
      headers.push(("accept-patch", "application/trickle-ice-sdpfrag"))
      @moonasgi.Response::new(resp.status, headers, resp.body)
    },
    summary="WHIP/WHEP resource capabilities",
    tags~,
    status_code=204,
    responses=options_responses,
  )
  router
}
