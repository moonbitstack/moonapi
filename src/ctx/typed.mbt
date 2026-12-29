///|
/// Typed extractor wrappers modelled after `axum::extract` for zero-reflection
/// route handlers. Each wrapper preserves its extracted value cleanly.
pub(all) struct Path[T](T)

///|
pub(all) struct Query[T](T)

///|
pub(all) struct Header[T](T)

///|
pub(all) struct Cookie[T](T)

///|
pub(all) struct JsonBody[T](T)

///|
pub(all) struct FormBody[T](T)

///|
pub(all) struct Dep[T](T)

///|
pub fn[T] Path::into_inner(self : Path[T]) -> T {
  self.0
}

///|
pub fn[T] Query::into_inner(self : Query[T]) -> T {
  self.0
}

///|
pub fn[T] Header::into_inner(self : Header[T]) -> T {
  self.0
}

///|
pub fn[T] Cookie::into_inner(self : Cookie[T]) -> T {
  self.0
}

///|
pub fn[T] JsonBody::into_inner(self : JsonBody[T]) -> T {
  self.0
}

///|
pub fn[T] FormBody::into_inner(self : FormBody[T]) -> T {
  self.0
}

///|
pub fn[T] Dep::into_inner(self : Dep[T]) -> T {
  self.0
}

///|
pub fn Context::extract_path(
  self : Context,
  name : String,
) -> Result[Path[String], Array[@schema.ValidationError]] {
  match self.param(name) {
    Some(v) => Ok(Path(v))
    None => Err([@schema.ValidationError::missing(["path", name])])
  }
}

///|
pub fn Context::extract_query(
  self : Context,
  name : String,
) -> Result[Query[String], Array[@schema.ValidationError]] {
  match self.query(name) {
    Some(v) => Ok(Query(v))
    None => Err([@schema.ValidationError::missing(["query", name])])
  }
}

///|
pub fn Context::extract_header(
  self : Context,
  name : String,
) -> Result[Header[String], Array[@schema.ValidationError]] {
  match self.scope.get_header(name) {
    Some(v) => Ok(Header(v))
    None => Err([@schema.ValidationError::missing(["header", name])])
  }
}

///|
pub fn Context::extract_cookie(
  self : Context,
  name : String,
) -> Result[Cookie[String], Array[@schema.ValidationError]] {
  match self.cookie(name) {
    Some(v) => Ok(Cookie(v))
    None => Err([@schema.ValidationError::missing(["cookie", name])])
  }
}

///|
pub fn Context::extract_json(
  self : Context,
) -> Result[JsonBody[Json], Array[@schema.ValidationError]] {
  match self.body_json() {
    Some(v) => Ok(JsonBody(v))
    None =>
      Err([
        @schema.ValidationError::type_error(
          ["body"],
          "json_invalid",
          "Input should be valid JSON",
        ),
      ])
  }
}
