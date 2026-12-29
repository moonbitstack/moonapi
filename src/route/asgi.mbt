// Standalone ASGI dispatch for `Router`, decoupled from `moonapi/openapi` so a
// service that only needs routing never links OpenAPI schema or docs code.

///|
/// Pure routing decision for one `(http_method, path)` pair against a `Router`.
pub(all) enum RouteDecision {
  Reached(Route, Map[String, String])
  MethodNotAllowed(Array[String])
  NotFound
}

///|
fn parse_verb(s : String) -> Method? {
  try @method.Method::of(s) catch {
    _ => None
  } noraise {
    m => Some(m)
  }
}

///|
fn unique_names(names : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for n in names {
    if !out.contains(n) {
      out.push(n)
    }
  }
  out
}

///|
/// Decide which route of `self` answers `(http_method, path)` without running it.
/// Matches `GET` routes for `HEAD` as well and collects allowed verbs for `405`.
pub fn Router::route_for(
  self : Router,
  http_method : String,
  path : String,
) -> RouteDecision {
  let verb = parse_verb(http_method)
  let allowed : Array[String] = []
  for route in self.routes {
    guard route.pattern.bind(path) is Some(params) else { continue }
    if verb is Some(v) && (route.verb == v || (v is Head && route.verb is Get)) {
      return Reached(route, params)
    }
    allowed.push(route.verb.name())
    if route.verb is Get {
      allowed.push("HEAD")
    }
  }
  if allowed.length() > 0 {
    MethodNotAllowed(unique_names(allowed))
  } else {
    NotFound
  }
}

///|
fn Router::slash_twin(self : Router, path : String) -> String? {
  if path == "/" {
    return None
  }
  let twin = if path.has_suffix("/") {
    path.trim_end(chars="/").to_owned()
  } else {
    path + "/"
  }
  guard !twin.is_empty() else { return None }
  for route in self.routes {
    if route.pattern.bind(twin) is Some(_) {
      return Some(twin)
    }
  }
  None
}

///|
fn router_json_error(
  status : Int32,
  detail : Json,
  headers : Array[(String, String)],
) -> @moonasgi.Response {
  @moonasgi.Response::new(
    status,
    [("content-type", "application/json"), ..headers],
    @moonjson.dump({ "detail": detail }),
  )
}

///|
fn router_exception_response(err : Error) -> @moonasgi.Response {
  match err {
    @exceptions.HttpException(status~, detail~, headers~) =>
      router_json_error(status, detail, headers)
    _ => router_json_error(500, Json("Internal Server Error"), [])
  }
}

///|
async fn router_read_body(receive : @moonasgi.Receive) -> Bytes {
  let buf = Buffer()
  for ;; {
    match receive() {
      HttpRequest(body~, more_body~) => {
        buf.write_bytesview(body)
        if !more_body {
          break
        }
      }
      _ => break
    }
  }
  buf.to_bytes()
}

///|
async fn router_send_response(
  send : @moonasgi.Send,
  resp : @moonasgi.Response,
) -> Unit {
  send(
    HttpResponseStart(status=resp.status, headers=resp.headers, trailers=false),
  )
  send(HttpResponseBody(body=resp.body, more_body=false))
}

///|
async fn router_send_stream(
  stream : @status.Stream,
  receive : @moonasgi.Receive,
  send : @moonasgi.Send,
  head : Bool,
) -> Unit {
  for links in stream.early_hints {
    send(HttpResponseEarlyHint(links~))
  }
  let trailing = stream.trailers && !head
  send(
    HttpResponseStart(
      status=stream.status,
      headers=stream.headers,
      trailers=trailing,
    ),
  )
  if head {
    send(HttpResponseBody(body=b"", more_body=false))
    return
  }
  let writer = @status.Writer::new(chunk => {
    send(HttpResponseBody(body=chunk, more_body=true))
  })
  let gone = Ref(false)
  @async.with_task_group(g => {
    g.spawn_bg(no_wait=true, () => {
      while !(receive() is HttpDisconnect) {

      }
      gone.val = true
      g.return_immediately(())
    })
    (stream.body)(writer)
  })
  if gone.val {
    return
  }
  send(HttpResponseBody(body=b"", more_body=false))
  if trailing {
    send(HttpResponseTrailers(headers=writer.trailers(), more_trailers=false))
  }
}

///|
async fn Router::run_matched(
  self : Router,
  route : Route,
  ctx : @ctx.Context,
) -> Reply {
  let hoops : Array[Hoop] = [..self.hoops, ..route.hoops]
  let mut next : async (@ctx.Context) -> Reply = c => {
    if route.validate && route.endpoint is Some(ep) {
      let errs = ep.validate(c)
      if errs.length() > 0 {
        return Buffered(@schema.unprocessable(errs))
      }
    }
    (route.run)(c) catch {
      e => Buffered(router_exception_response(e))
    }
  }
  for hoop in hoops.rev() {
    let inner = next
    next = c => hoop(c, inner)
  }
  next(ctx) catch {
    e => Buffered(router_exception_response(e))
  }
}

///|
/// Compile this `Router` directly into a standalone `@moonasgi.AsgiApp` without
/// linking `moonapi/openapi` or constructing a full `App`.
pub fn Router::to_asgi(
  self : Router,
  redirect_slashes~ : Bool = true,
) -> @moonasgi.AsgiApp {
  (scope, receive, send) => {
    match scope {
      Http(hs) => {
        let verb = parse_verb(hs.http_method)
        match self.route_for(hs.http_method, hs.path) {
          Reached(route, params) => {
            let req : @moonasgi.Request = {
              http_method: hs.http_method,
              path: hs.path,
              query_string: hs.query_string,
              headers: hs.headers,
              body: router_read_body(receive),
            }
            let ctx = @ctx.Context::new(req, params~, scope=hs)
            match self.run_matched(route, ctx) {
              Buffered(resp) => router_send_response(send, resp)
              Streamed(stream) =>
                router_send_stream(stream, receive, send, verb is Some(Head))
            }
            ctx.background.run()
          }
          MethodNotAllowed(methods) =>
            router_send_response(
              send,
              router_json_error(405, Json("Method Not Allowed"), [
                ("allow", methods.join(", ")),
              ]),
            )
          NotFound =>
            if redirect_slashes && self.slash_twin(hs.path) is Some(twin) {
              let query = @utf8.decode_lossy(hs.query_string)
              let location = hs.root_path +
                twin +
                (if query.is_empty() { "" } else { "?" + query })
              router_send_response(send, @status.redirect(location))
            } else {
              router_send_response(
                send,
                router_json_error(404, Json("Not Found"), []),
              )
            }
        }
      }
      WebSocket(ws) => {
        for route in self.ws_routes {
          guard route.pattern.bind(ws.path) is Some(params) else { continue }
          let socket = @socket.WebSocket::new(ws, receive, send, params~)
          (route.handler)(socket) catch {
            @socket.Disconnected(..) => ()
            e => raise e
          }
          return
        }
        send(WebSocketClose(code=1000, reason=""))
      }
      WebTransport(_) => ()
      Lifespan(_) =>
        for ;; {
          match receive() {
            LifespanStartup => send(LifespanStartupComplete)
            LifespanShutdown => {
              send(LifespanShutdownComplete)
              return
            }
            _ => ()
          }
        }
    }
  }
}
