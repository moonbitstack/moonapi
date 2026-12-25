// Standalone Router::to_asgi tests without linking moonapi/openapi.

///|
async test "Router::to_asgi routes HTTP requests, hoops, HEAD, 405, 307, 404, and HttpException" {
  let r = Router::new()
  r.hoop(async fn(ctx, next) {
    match next(ctx) {
      Buffered(resp) => {
        let headers = resp.headers.copy()
        headers.push(("x-router-hoop", "on"))
        Buffered(@moonasgi.Response::new(resp.status, headers, resp.body))
      }
      other => other
    }
  })
  r.get("/items/{id:int}", ctx => {
    @status.text(200, "item:" + ctx.param("id").unwrap())
  })
  r.get("/fail", _ctx => raise @exceptions.http_error(418, "teapot"))
  let client = @testing.Client::new(r.to_asgi())

  let ok = client.request(http_method="GET", path="/items/7")
  assert_eq(ok.status, 200)
  assert_eq(ok.body, b"item:7")
  assert_true(ok.headers.contains(("x-router-hoop", "on")))

  let head = client.request(http_method="HEAD", path="/items/7")
  assert_eq(head.status, 200)

  let mna = client.request(http_method="POST", path="/items/7")
  assert_eq(mna.status, 405)
  assert_true(mna.headers.contains(("allow", "GET, HEAD")))

  let redir = client.request(http_method="GET", path="/items/7/?q=1")
  assert_eq(redir.status, 307)
  assert_true(redir.headers.contains(("location", "/items/7?q=1")))

  let miss = client.request(http_method="GET", path="/unknown")
  assert_eq(miss.status, 404)

  let err = client.request(http_method="GET", path="/fail")
  assert_eq(err.status, 418)
  assert_true(@utf8.decode_lossy(err.body).contains("teapot"))

  // With redirect_slashes=false, trailing slash is 404.
  let strict = @testing.Client::new(r.to_asgi(redirect_slashes=false))
  let strict_miss = strict.request(http_method="GET", path="/items/7/")
  assert_eq(strict_miss.status, 404)
}
