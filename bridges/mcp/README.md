# moonapi-mcp

MCP tool server and agent-skill bridge for [`moonbitstack/moonapi`](https://github.com/moonbitstack/moonapi).

```moonbit
async test {
  let app = @moonapi.App::new()
  app.get(
    "/pets/{id}",
    ctx => @moonapi.text(200, "pet " + ctx.param("id").unwrap_or("")),
    summary="Fetch one pet",
    endpoint=@endpoint.Endpoint::new(
      params=[@endpoint.Param::new("id", @endpoint.InPath, schema=SStr)],
    ),
  )
  app.describe(title="petstore")
  @agent.expose(app)

  let skill = app.handle({
    http_method: "GET",
    path: "/SKILL.md",
    query_string: b"",
    headers: [],
    body: b"",
  })
  assert_eq(skill.header("content-type"), Some("text/markdown; charset=utf-8"))
  let markdown = @utf8.decode_lossy(skill.body)
  assert_eq(markdown.contains("- MCP endpoint: `/mcp`"), true)
  assert_eq(markdown.contains("| `get_pets_id` | `GET /pets/{id}` |"), true)
}
```
