///|
/// Open contract for extracting a typed value from a request `Context`.
/// Implementations stay total by returning `Err(...)` with FastAPI-shaped
/// `ValidationError` entries rather than raising.
pub(open) trait Extractor {
  fn extract(Context) -> Result[Self, Array[@schema.ValidationError]]
}

///|
/// Extract a value of type `T` from this request context via its `Extractor`
/// implementation.
pub fn[T : Extractor] Context::extract(
  self : Context,
) -> Result[T, Array[@schema.ValidationError]] {
  T::extract(self)
}

///|
/// Validate and decode the JSON request body against a `@moonmodel.Model`
/// description, reusing `Schema::of_model` and `Context::body_validated`.
pub fn[T : @json.FromJson] Context::body_model(
  self : Context,
  model : @moonmodel.Model,
  known~ : Array[@moonmodel.Model] = [],
) -> Result[T, Array[@schema.ValidationError]] {
  let (schema, _) = @schema.Schema::of_model(model, known~)
  self.body_validated(schema)
}
