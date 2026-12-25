///|
priv struct Created(String)

///|
impl IntoResponse for Created with fn into_response(self) {
  let Created(msg) = self
  text(HTTP_201_CREATED, msg)
}

///|
test "IntoResponse converts built-in and custom values" {
  let s = reply("hello")
  assert_eq(s.status, HTTP_200_OK)
  assert_eq(s.body, b"hello")
  assert_eq(s.header("content-type"), Some("text/plain; charset=utf-8"))

  let b = reply(b"\x01\x02")
  assert_eq(b.status, HTTP_200_OK)
  assert_eq(b.body, b"\x01\x02")

  let payload : Json = { "ok": true }
  let j = reply(payload)
  assert_eq(j.status, HTTP_200_OK)
  assert_eq(j.header("content-type"), Some("application/json"))

  let existing = text(HTTP_204_NO_CONTENT, "")
  assert_eq(reply(existing).status, HTTP_204_NO_CONTENT)

  let custom = reply(Created("made"))
  assert_eq(custom.status, HTTP_201_CREATED)
  assert_eq(custom.body, b"made")
}
