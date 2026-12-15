///|
/// Cached dependency resolution (`@di.CachedResolver`) and HTTP response caching (`ResponseCache::hoop`).
///
///     moon run src/examples/33-cache-and-di --target native
#coverage.skip
async fn main {
  let now = Ref(1000L)
  let resolver : @di.CachedResolver[String] = @di.CachedResolver::new(
    cap=16L,
    ttl_ms=5000L,
    clock=fn() { now.val },
  )
  let loads = Ref(0)
  let cfg1 = resolver.resolve("greeting", fn() {
    loads.val = loads.val + 1
    "hello"
  })
  let cfg2 = resolver.resolve("greeting", fn() {
    loads.val = loads.val + 1
    "hello-again"
  })
  println(
    "di: cfg1=\{cfg1} cfg2=\{cfg2} loads=\{loads.val} hits=\{resolver.stats().hit_count}",
  )

  let rc = @moonapi.ResponseCache::new(cap=16L, ttl_ms=5000L, clock=fn() {
    now.val
  })
  let hits = Ref(0)
  let app = @moonapi.App::new()
  app.get(
    "/items",
    fn(ctx) {
      hits.val = hits.val + 1
      let tag = ctx.query("tag").unwrap_or("all")
      @moonapi.text(200, "\{tag}#\{hits.val}")
    },
    hoops=[rc.hoop()],
  )

  let r1 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"tag=v1",
    headers: [],
    body: b"",
  })
  let r2 = app.handle({
    http_method: "GET",
    path: "/items",
    query_string: b"tag=v1",
    headers: [],
    body: b"",
  })
  println(
    "http: r1=\{@utf8.decode_lossy(r1.body)} r2=\{@utf8.decode_lossy(r2.body)} handler_calls=\{hits.val} cache_hits=\{rc.stats().hit_count}",
  )
}
