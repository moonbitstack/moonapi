// Serving: the ASGI application an `App` compiles to. HTTP requests are matched to routes, then
// mounts, then answered 405 or 404; WebSocket connections the same way; the lifespan runs the
// hooks. Every request goes this one way, the layers outermost.

///|
/// Compile the app to an ASGI application a server can run: the layers around the router, in
/// registration order with the first outermost.
pub fn App::to_asgi(self : App) -> @moonasgi.AsgiApp {
  self.serve_docs()
  let mounted = self.mounts.map(entry => {
    let (prefix, target) = entry
    let app = match target {
      Sub(sub) => sub.to_asgi()
      Asgi(app) => app
    }
    (prefix, app)
  })
  let router : @moonasgi.AsgiApp = (scope, receive, send) => {
    match scope {
      Http(hs) => self.serve_http(hs, receive, send, mounted)
      WebSocket(ws) => self.serve_websocket(ws, receive, send, mounted)
      WebTransport(_) => ()
      Lifespan(ls) => self.serve_lifespan(ls, receive, send)
    }
  }
  @mid.stack(self.layers, router)
}

///|
/// Run `request` through the app in-process and return the response, the way a server would
/// see it answered: the same ASGI path, layers included (← Starlette's `TestClient`). A
/// streamed response comes back with its body joined.
pub async fn App::handle(
  self : App,
  request : @moonasgi.Request,
) -> @moonasgi.Response {
  let scope = @moonasgi.HttpScope::new(
    http_method=request.http_method,
    path=request.path,
    query_string=request.query_string,
    headers=request.headers,
  )
  let delivered = Ref(false)
  let done = Ref(false)
  let finished = @cond_var.Cond()
  let status = Ref(500)
  let headers : Ref[Array[(String, String)]] = Ref([])
  let body = Buffer()
  let receive : @moonasgi.Receive = async fn() {
    if !delivered.val {
      delivered.val = true
      return @moonasgi.Event::HttpRequest(body=request.body, more_body=false)
    }
    while !done.val {
      finished.wait()
    }
    @moonasgi.Event::HttpDisconnect
  }
  let send : @moonasgi.Send = event => {
    match event {
      HttpResponseStart(status=s, headers=h, ..) => {
        status.val = s
        headers.val = h
      }
      HttpResponseBody(body=b, more_body~) => {
        body.write_bytesview(b)
        if !more_body {
          done.val = true
          finished.broadcast()
        }
      }
      _ => ()
    }
  }
  self.to_asgi()(Http(scope), receive, send)
  done.val = true
  finished.broadcast()
  @moonasgi.Response::new(status.val, headers.val, body.to_bytes())
}

///|
/// What a request reaches before anything runs: the route that answers it with
/// the parameters its template bound, or — when the path belongs to a route but
/// the method does not — the methods the path does answer, or nothing.
pub(all) enum RouteMatch {
  Reached(@route.Route, Map[String, String])
  MethodNotAllowed(Array[String])
  NotFound
}

///|
pub impl Debug for RouteMatch with fn to_repr(self) {
  match self {
    Reached(route, params) =>
      Debug::to_repr(
        "reached \{route.verb.name()} \{route.path} with \{params.length()} parameter(s)",
      )
    MethodNotAllowed(methods) =>
      Debug::to_repr("405, allowing " + methods.join(", "))
    NotFound => Debug::to_repr("404")
  }
}

///|
pub extend RouteMatch with Debug::{to_repr}

///|
/// The decision `App::handle` makes for a request, without running anything.
pub fn App::route_for(
  self : App,
  http_method : String,
  path : String,
) -> RouteMatch {
  let verb = parse_method(http_method)
  let allowed : Array[String] = []
  for route in self.router.routes {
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
    MethodNotAllowed(dedupe(allowed))
  } else {
    NotFound
  }
}

///|
/// An HTTP request: the first route whose path and method match, else the first mount it lies
/// under, else `405` (a path matched, no method did) or `404`, through the status handlers.
async fn App::serve_http(
  self : App,
  hs : @moonasgi.HttpScope,
  receive : @moonasgi.Receive,
  send : @moonasgi.Send,
  mounted : Array[(String, @moonasgi.AsgiApp)],
) -> Unit {
  let verb = parse_method(hs.http_method)
  let decision = self.route_for(hs.http_method, hs.path)
  if decision is Reached(route, params) {
    self.answer(route, params, hs, receive, send, head=verb is Some(Head))
    return
  }
  if mount_for(mounted, hs.path) is Some((app, rest, prefix)) {
    let scope : @moonasgi.HttpScope = {
      ..hs,
      path: rest,
      raw_path: strip_raw(hs.raw_path, prefix),
      root_path: hs.root_path + prefix,
    }
    app(Http(scope), receive, send)
    return
  }
  if decision is NotFound &&
    self.redirect_slashes &&
    self.slash_twin(hs.path) is Some(twin) {
    let query = @utf8.decode_lossy(hs.query_string)
    let location = hs.root_path +
      twin +
      (if query.is_empty() { "" } else { "?" + query })
    send_response(send, @status.redirect(location))
    return
  }
  let ctx = @ctx.Context::new(request_of(hs, b""), scope=hs)
  let resp = match decision {
    MethodNotAllowed(methods) =>
      http_exception_response(405, Json("Method Not Allowed"), [
        ("allow", methods.join(", ")),
      ])
    _ => http_exception_response(404, Json("Not Found"), [])
  }
  send_response(send, self.apply_status(ctx, resp))
}

///|
/// Answer a matched route: read the body, run the route, send what it produced, then run the
/// background tasks.
async fn App::answer(
  self : App,
  route : @route.Route,
  params : Map[String, String],
  hs : @moonasgi.HttpScope,
  receive : @moonasgi.Receive,
  send : @moonasgi.Send,
  head~ : Bool,
) -> Unit {
  let ctx = @ctx.Context::new(
    request_of(hs, read_body(receive)),
    params~,
    scope=hs,
  )
  match self.run_route(route, ctx) {
    Buffered(resp) => send_response(send, resp)
    Streamed(stream) => send_stream(stream, receive, send, head)
  }
  ctx.background.run()
}

///|
/// The route's hoops, outermost first, around its security, validation, dependencies and
/// handler. Whatever fails becomes a response here, so what comes back is always something to
/// send.
async fn App::run_route(
  self : App,
  route : @route.Route,
  ctx : @ctx.Context,
) -> @route.Reply {
  let mut next : async (@ctx.Context) -> @route.Reply = c => {
    self.guarded(route, c)
  }
  for hoop in route.hoops.rev() {
    let inner = next
    next = c => hoop(c, inner)
  }
  next(ctx) catch {
    e => Buffered(self.dispatch_exception(ctx, e))
  }
}

///|
/// Security, then validation, then the declared dependencies around the handler.
async fn App::guarded(
  self : App,
  route : @route.Route,
  ctx : @ctx.Context,
) -> @route.Reply {
  if self.enforce_security(ctx, route.security) is Some(denied) {
    return Buffered(self.apply_status(ctx, denied))
  }
  if route.validate && route.endpoint is Some(ep) {
    let errs = ep.validate(ctx)
    if errs.length() > 0 {
      return Buffered(self.apply_status(ctx, @schema.unprocessable(errs)))
    }
  }
  self.run_with_deps(route.dependencies, () => (route.run)(ctx)) catch {
    e => Buffered(self.dispatch_exception(ctx, e))
  }
}

///|
fn unresolved_dep(key : String) -> Error {
  @exceptions.http_error(500, "Unresolved dependency: " + key)
}

///|
async fn[T] App::run_with_deps(
  self : App,
  keys : Array[String],
  body : async () -> T,
) -> T {
  if keys.is_empty() {
    return body()
  }
  let scope = match self.deps {
    Some(d) => (d.open)()
    None => raise unresolved_dep(keys[0])
  }
  if keys.iter().find_first(k => !(scope.resolve)(k)) is Some(missing) {
    let err = unresolved_dep(missing)
    (scope.close)(Some(err))
    raise err
  }
  let outcome : Result[T, Error] = Ok(body()) catch { err => Err(err) }
  match outcome {
    Ok(reply) => {
      (scope.close)(None)
      reply
    }
    Err(err) => {
      (scope.close)(Some(err))
      raise err
    }
  }
}

///|
fn App::enforce_security(
  self : App,
  ctx : @ctx.Context,
  reqs : Array[@security.SecurityRequirement],
) -> @moonasgi.Response? {
  if reqs.is_empty() {
    return None
  }
  let now = (self.clock)()
  let mut enforceable = false
  let mut last : @moonasgi.Response? = None
  for r in reqs {
    guard self.enforcers.get(r.scheme) is Some(enf) else { continue }
    enforceable = true
    match enf(ctx, @security.SecurityScopes::new(scopes=r.scopes), now) {
      Ok(_) => return None
      Err(resp) => last = Some(resp)
    }
  }
  if enforceable {
    last
  } else {
    None
  }
}

///|
fn App::apply_status(
  self : App,
  ctx : @ctx.Context,
  resp : @moonasgi.Response,
) -> @moonasgi.Response {
  match self.status_handlers.get(resp.status) {
    Some(h) => h(ctx)
    None => resp
  }
}

///|
fn App::dispatch_exception(
  self : App,
  ctx : @ctx.Context,
  err : Error,
) -> @moonasgi.Response {
  for h in self.exception_handlers {
    if h(ctx, err) is Some(resp) {
      return resp
    }
  }
  self.apply_status(ctx, default_exception_response(err))
}

///|
fn default_exception_response(err : Error) -> @moonasgi.Response {
  match err {
    @exceptions.HttpException(status~, detail~, headers~) =>
      http_exception_response(status, detail, headers)
    _ => http_exception_response(500, Json("Internal Server Error"), [])
  }
}

///|
fn http_exception_response(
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
