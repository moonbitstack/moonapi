///|
priv struct MiniEngine {}

///|
impl @pug_spec.TemplateEngine for MiniEngine with fn has_template(_self, name) {
  name == "hello.html"
}

///|
impl @pug_spec.TemplateEngine for MiniEngine with fn render_source(
  _self,
  source,
  ctx,
) {
  let who = match ctx.get("who") {
    Some(Text(s)) => s
    _ => "world"
  }
  source.to_owned().replace(old="{{who}}", new=who)
}

///|
impl @pug_spec.TemplateEngine for MiniEngine with fn render_values(
  self,
  name,
  ctx,
) {
  if name == "hello.html" {
    @pug_spec.TemplateEngine::render_source(self, "<h1>Hello {{who}}</h1>", ctx)
  } else {
    raise @pug_spec.unknown("template", name)
  }
}

///|
async fn main {
  let app = @moonapi.App::new()
  let pages = @templates.Templates::of_engine(MiniEngine::{ })
  app.get("/hello", ctx => {
    pages.response(ctx, "hello.html", context=Map([("who", Json("moonapi"))]))
  })
  let resp = app.handle({
    http_method: "GET",
    path: "/hello",
    query_string: b"",
    headers: [],
    body: b"",
  })
  let body = @utf8.decode(resp.body) catch { _ => "" }
  println(
    "moonapi 32-custom-template-engine: status=\{resp.status} body=\{body}",
  )
}
