///|
test "radix static beats param beats wildcard and detects conflicts" {
  let tree : RadixTree[String] = RadixTree::new()
  tree.insert("/items/special", "static")
  tree.insert("/items/{id:int}", "int_param")
  tree.insert("/files/{rest:path}", "wild")
  assert_eq(tree.lookup("/items/special").map(p => p.0), Some("static"))
  match tree.lookup("/items/42") {
    Some((name, params)) => {
      assert_eq(name, "int_param")
      assert_eq(params.get("id"), Some("42"))
    }
    None => fail("expected int_param match")
  }
  match tree.lookup("/files/a/b/c.txt") {
    Some((name, params)) => {
      assert_eq(name, "wild")
      assert_eq(params.get("rest"), Some("a/b/c.txt"))
    }
    None => fail("expected wildcard match")
  }
  let mut conflicted = false
  tree.insert("/items/{slug}", "conflict") catch {
    RadixConflict(_) => conflicted = true
  }
  assert_true(conflicted)
}

///|
test "host matching and api version extraction" {
  assert_true(match_host("*.example.com", "api.example.com:8443"))
  assert_false(match_host("*.example.com", "example.com"))
  assert_true(match_host("api.example.com", "API.EXAMPLE.COM"))
  assert_eq(version_prefix(2), "/v2")
  assert_eq(extract_api_version("/v2/orders", None), Some(2))
  assert_eq(extract_api_version("/orders", Some("3")), Some(3))
  assert_eq(extract_api_version("/orders", None), None)
}
