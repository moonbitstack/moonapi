// Mounting, WebSocket/lifespan protocol adapters, and HTTP body/stream helpers.

///|
fn parse_method(s : String) -> @route.Method? {
  try @method.Method::of(s) catch {
    _ => None
  } noraise {
    m => Some(m)
  }
}

///|
fn strip_prefix(prefix : String, path : String) -> String? {
  let pp = @route.segments(prefix)
  let ph = @route.segments(path)
  if pp.length() > ph.length() {
    return None
  }
  for i, seg in pp {
    if seg != ph[i] {
      return None
    }
  }
  let rest = ph[pp.length():].iter().map(s => "/" + s).collect().join("")
  Some(if rest == "" { "/" } else { rest })
}

///|
fn mount_for(
  mounted : Array[(String, @moonasgi.AsgiApp)],
  path : String,
) -> (@moonasgi.AsgiApp, String, String)? {
  for entry in mounted {
    let (prefix, app) = entry
    if strip_prefix(prefix, path) is Some(rest) {
      return Some((app, rest, @route.join_prefix(prefix, "")))
    }
  }
  None
}

///|
fn strip_raw(raw : Bytes?, prefix : String) -> Bytes? {
  raw.map(raw => strip_bytes(raw, prefix))
}

///|
fn strip_bytes(raw : Bytes, prefix : String) -> Bytes {
  let p = @utf8.encode(prefix)
  if raw.length() >= p.length() && raw[:p.length()] == p[:] {
    let rest = raw[p.length():].to_owned()
    if rest.length() == 0 {
      b"/"
    } else {
      rest
    }
  } else {
    raw
  }
}

///|
fn request_of(hs : @moonasgi.HttpScope, body : Bytes) -> @moonasgi.Request {
  {
    http_method: hs.http_method,
    path: hs.path,
    query_string: hs.query_string,
    headers: hs.headers,
    body,
  }
}

///|
async fn read_body(receive : @moonasgi.Receive) -> Bytes {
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
async fn send_response(
  send : @moonasgi.Send,
  resp : @moonasgi.Response,
) -> Unit {
  send(
    HttpResponseStart(status=resp.status, headers=resp.headers, trailers=false),
  )
  send(HttpResponseBody(body=resp.body, more_body=false))
}

///|
async fn send_stream(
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
fn App::slash_twin(self : App, path : String) -> String? {
  if path == "/" {
    return None
  }
  let twin = if path.has_suffix("/") {
    path.trim_end(chars="/").to_owned()
  } else {
    path + "/"
  }
  guard !twin.is_empty() else { return None }
  for route in self.router.routes {
    if route.pattern.bind(twin) is Some(_) {
      return Some(twin)
    }
  }
  None
}

///|
fn dedupe(names : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for n in names {
    if !out.contains(n) {
      out.push(n)
    }
  }
  out
}

///|
async fn App::serve_websocket(
  self : App,
  ws : @moonasgi.WebSocketScope,
  receive : @moonasgi.Receive,
  send : @moonasgi.Send,
  mounted : Array[(String, @moonasgi.AsgiApp)],
) -> Unit {
  for route in self.router.ws_routes {
    guard route.pattern.bind(ws.path) is Some(params) else { continue }
    let socket = @socket.WebSocket::new(ws, receive, send, params~)
    let hs = handshake(ws)
    let ctx = @ctx.Context::new(request_of(hs, b""), params~, scope=hs)
    if self.enforce_security(ctx, route.security) is Some(denied) {
      socket.deny(self.apply_status(ctx, denied))
      return
    }
    let mut called = false
    self.run_with_deps(route.dependencies, () => {
      called = true
      (route.handler)(socket)
    }) catch {
      @socket.Disconnected(..) => ()
      e =>
        if called {
          raise e
        } else {
          socket.deny(self.dispatch_exception(ctx, e))
        }
    }
    return
  }
  if mount_for(mounted, ws.path) is Some((app, rest, prefix)) {
    let scope : @moonasgi.WebSocketScope = {
      ..ws,
      path: rest,
      raw_path: strip_raw(ws.raw_path, prefix),
      root_path: ws.root_path + prefix,
    }
    app(WebSocket(scope), receive, send)
    return
  }
  send(WebSocketClose(code=1000, reason=""))
}

///|
fn handshake(ws : @moonasgi.WebSocketScope) -> @moonasgi.HttpScope {
  {
    http_version: ws.http_version,
    http_method: "GET",
    scheme: ws.scheme,
    path: ws.path,
    raw_path: ws.raw_path,
    query_string: ws.query_string,
    root_path: ws.root_path,
    headers: ws.headers,
    client: ws.client,
    server: ws.server,
    asgi: ws.asgi,
    extensions: ws.extensions,
    state: ws.state,
  }
}

///|
async fn App::serve_lifespan(
  self : App,
  scope : @moonasgi.LifespanScope,
  receive : @moonasgi.Receive,
  send : @moonasgi.Send,
) -> Unit {
  for ;; {
    match receive() {
      LifespanStartup =>
        match self.start(scope.state) {
          None => send(LifespanStartupComplete)
          Some(why) => {
            send(LifespanStartupFailed(message=why))
            return
          }
        }
      LifespanShutdown => {
        match self.stop(scope.state) {
          None => send(LifespanShutdownComplete)
          Some(why) => send(LifespanShutdownFailed(message=why))
        }
        return
      }
      _ => ()
    }
  }
}

///|
async fn App::start(self : App, state : Map[String, Json]) -> String? {
  for hook in self.startup_hooks {
    hook(state) catch {
      err => return Some(err.to_string())
    }
  }
  for mount in self.mounts {
    if mount.1 is Sub(sub) && sub.start(state) is Some(why) {
      return Some(why)
    }
  }
  None
}

///|
async fn App::stop(self : App, state : Map[String, Json]) -> String? {
  let mut failure = None
  for i = self.mounts.length() - 1; i >= 0; i = i - 1 {
    if self.mounts[i].1 is Sub(sub) &&
      sub.stop(state) is Some(why) &&
      failure is None {
      failure = Some(why)
    }
  }
  for i = self.shutdown_hooks.length() - 1; i >= 0; i = i - 1 {
    self.shutdown_hooks[i](state) catch {
      err => if failure is None { failure = Some(err.to_string()) }
    }
  }
  failure
}
