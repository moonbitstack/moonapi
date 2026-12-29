///|
/// A structured field-level issue inside an RFC 9457 `ProblemDetails` document.
#derive(Eq, Debug)
pub(all) struct ProblemIssue {
  loc : Array[String]
  msg : String
  kind : String
}

///|
pub fn ProblemIssue::to_json(self : ProblemIssue) -> Json {
  Json({ "loc": Json(self.loc), "msg": Json(self.msg), "type": Json(self.kind) })
}

///|
/// RFC 9457 `application/problem+json` error payload.
#derive(Eq, Debug)
pub(all) struct ProblemDetails {
  type_ : String
  title : String
  status : Int32
  detail : String
  instance : String
  errors : Array[ProblemIssue]
}

///|
pub fn ProblemDetails::new(
  status : Int32,
  title : String,
  detail~ : String = "",
  type_~ : String = "about:blank",
  instance~ : String = "",
  errors~ : Array[ProblemIssue] = [],
) -> ProblemDetails {
  { type_, title, status, detail, instance, errors, }
}

///|
/// Map an HTTP status code to `@moonward.ErrorClass` (`Refused`/`Exceeded`/`Broken`).
pub impl @moonward.ErrorClassified for ProblemDetails with fn error_class(self) {
  @moonward.ErrorClass::of_http_status(self.status)
}

///|
pub extend ProblemDetails with @moonward.ErrorClassified::{error_class}

///|
pub impl @moonward.ErrorClassified for HttpException with fn error_class(self) {
  let HttpException(status~, ..) = self
  @moonward.ErrorClass::of_http_status(status)
}

///|
pub extend HttpException with @moonward.ErrorClassified::{error_class}

///|
pub fn ProblemDetails::to_json(self : ProblemDetails) -> Json {
  let m : Map[String, Json] = Map([
    ("type", Json(self.type_)),
    ("title", Json(self.title)),
    ("status", Json(self.status.to_double())),
  ])
  if self.detail != "" {
    m["detail"] = Json(self.detail)
  }
  if self.instance != "" {
    m["instance"] = Json(self.instance)
  }
  if !self.errors.is_empty() {
    m["errors"] = Json(self.errors.map(e => e.to_json()))
  }
  Json(m)
}

///|
/// Encode as an `application/problem+json` ASGI response.
pub fn ProblemDetails::to_response(
  self : ProblemDetails,
  headers~ : Array[(String, String)] = [],
) -> @moonasgi.Response {
  @moonasgi.Response::new(
    self.status,
    [("content-type", "application/problem+json"), ..headers],
    @moonjson.dump(self.to_json()),
  )
}

///|
/// Return whether the request's `Accept` header prefers `application/problem+json`.
pub fn prefers_problem_json(accept : String) -> Bool {
  accept.to_lower().contains("application/problem+json")
}
