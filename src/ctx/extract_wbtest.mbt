///|
priv struct PageQuery {
  limit : Int32
}

///|
fn parse_pos_int(raw : String) -> Int32? {
  if raw.length() == 0 {
    return None
  }
  let mut acc = 0
  for i in 0..<raw.length() {
    let ch = raw.at(i).to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    acc = acc * 10 + (ch - 48)
  }
  Some(acc)
}

///|
impl Extractor for PageQuery with fn extract(ctx) {
  match ctx.query("limit") {
    None => Ok({ limit: 10, })
    Some(raw) =>
      match parse_pos_int(raw) {
        Some(n) => Ok({ limit: n, })
        None =>
          Err([
            @schema.ValidationError::type_error(
              ["query", "limit"],
              "int_parsing",
              "Input should be a valid integer",
            ),
          ])
      }
  }
}

///|
#derive(FromJson)
priv struct ItemPayload {
  name : String
}

///|
test "Context::extract invokes custom Extractor implementation" {
  let ok_req : @moonasgi.Request = {
    http_method: "GET",
    path: "/items",
    query_string: b"limit=25",
    headers: [],
    body: b"",
  }
  match (Context::new(ok_req).extract() : Result[PageQuery, _]) {
    Ok(q) => assert_eq(q.limit, 25)
    Err(_) => fail("expected Ok")
  }
  let bad_req : @moonasgi.Request = { ..ok_req, query_string: b"limit=nope", }
  match (Context::new(bad_req).extract() : Result[PageQuery, _]) {
    Ok(_) => fail("expected Err")
    Err(errs) => {
      assert_eq(errs.length(), 1)
      assert_eq(errs[0].loc, ["query", "limit"])
    }
  }
}

///|
test "Context::body_model validates against moonmodel description" {
  let model = @moonmodel.Model::new("Item", [
    @moonmodel.Field::new("name", Text, check=@moonmodel.Check::new(shortest=2)),
  ])
  let ok_req : @moonasgi.Request = {
    http_method: "POST",
    path: "/items",
    query_string: b"",
    headers: [("content-type", "application/json")],
    body: b"{\"name\":\"ok\"}",
  }
  match (Context::new(ok_req).body_model(model) : Result[ItemPayload, _]) {
    Ok(item) => assert_eq(item.name, "ok")
    Err(_) => fail("expected Ok")
  }
  let bad_req : @moonasgi.Request = { ..ok_req, body: b"{\"name\":\"x\"}", }
  match (Context::new(bad_req).body_model(model) : Result[ItemPayload, _]) {
    Ok(_) => fail("expected Err")
    Err(errs) => assert_eq(errs.length() > 0, true)
  }
}
