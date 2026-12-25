///|
/// Open contract for converting handler return values into `@moonasgi.Response`.
pub(open) trait IntoResponse {
  fn into_response(Self) -> @moonasgi.Response
}

///|
/// Return an already constructed ASGI response unchanged.
pub impl IntoResponse for @moonasgi.Response with fn into_response(self) {
  self
}

///|
/// Convert a `String` into a `200 OK` UTF-8 plain-text response.
pub impl IntoResponse for String with fn into_response(self) {
  text(HTTP_200_OK, self)
}

///|
/// Convert raw `Bytes` into a `200 OK` binary response.
pub impl IntoResponse for Bytes with fn into_response(self) {
  file_response(self)
}

///|
/// Convert a `Json` value into a `200 OK` JSON response.
pub impl IntoResponse for Json with fn into_response(self) {
  json(HTTP_200_OK, self)
}

///|
/// Convert any `IntoResponse` value into its `@moonasgi.Response`.
pub fn[T : IntoResponse] reply(value : T) -> @moonasgi.Response {
  value.into_response()
}
