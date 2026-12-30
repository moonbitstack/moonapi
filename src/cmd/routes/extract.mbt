///|
/// Static classification of a route handler parameter or return type.
priv enum ParamKind {
  Context
  Background
  Path
  Query
  Header
  Cookie
  JsonBody
  FormBody
  Dep
  Unknown
}

///|
priv struct ExtractedParam {
  name : String
  kind : ParamKind
  optional : Bool
}

///|
/// Strip any leading package qualifier (`@ctx.`, `@moonapi.`, etc.) from a
/// type constructor name while preserving generic arguments.
fn strip_pkg_prefix(ty : StringView) -> String {
  let bracket = ty.find("[")
  let head = match bracket {
    Some(i) => ty[:i]
    None => ty
  }
  let tail = match bracket {
    Some(i) => ty[i:]
    None => ""
  }
  let bare_head = match head.rev_find(".") {
    Some(i) => head[i + 1:]
    None => head
  }
  bare_head.to_owned() + tail.to_owned()
}

///|
fn is_stream_return(returns : String?) -> Bool {
  match returns {
    Some(t) => strip_pkg_prefix(t) == "Stream" || t.contains("Stream")
    None => false
  }
}

///|
fn is_response_return(returns : String?) -> Bool {
  match returns {
    Some(t) => {
      let bare = strip_pkg_prefix(t)
      bare == "Response"
    }
    None => false
  }
}

///|
/// Classify a handler parameter into a request source extractor or context slot.
fn classify_param(param : @gen.Param) -> ExtractedParam {
  let name = param.name.unwrap_or("_")
  let pass_opt = match param.pass {
    Optional | Defaulted => true
    Positional | Labelled => false
  }
  guard param.ty is Some(raw_ty) else {
    return { name, kind: Unknown, optional: pass_opt, }
  }
  let bare = strip_pkg_prefix(raw_ty)
  let ty_opt = @gen.is_optional(bare)
  let normalized = if ty_opt && bare.has_suffix("?") {
    bare[:bare.length() - 1].to_owned()
  } else {
    bare
  }
  let kind = match normalized {
    "Context" => Context
    "BackgroundTasks" => Background
    _ =>
      match @gen.type_args(normalized) {
        Some(("Path", [_])) => Path
        Some(("Query", [_])) => Query
        Some(("Header", [_])) => Header
        Some(("Cookie", [_])) => Cookie
        Some(("JsonBody", [_])) | Some(("Json", [_])) => JsonBody
        Some(("FormBody", [_])) | Some(("Form", [_])) => FormBody
        Some(("Dep", [_])) => Dep
        _ => Unknown
      }
  }
  { name, kind, optional: pass_opt || ty_opt, }
}

///|
fn has_typed_extractors(params : Array[ExtractedParam]) -> Bool {
  for p in params {
    match p.kind {
      Path | Query | Header | Cookie | JsonBody | FormBody | Dep => return true
      Context | Background | Unknown => ()
    }
  }
  false
}

///|
/// Build the argument binding expression for a typed extractor parameter.
fn extractor_binding(p : ExtractedParam, idx : Int32) -> (String, String) {
  let slot = "_p\{idx}"
  let key = @quote.string(p.name).to_string()
  let expr = match p.kind {
    Context => "ctx"
    Background => "ctx.background"
    Path => "ctx.extract_path(\{key})"
    Query =>
      if p.optional {
        "Ok(ctx.query(\{key}))"
      } else {
        "ctx.extract_query(\{key})"
      }
    Header =>
      if p.optional {
        "Ok(ctx.scope.get_header(\{key}))"
      } else {
        "ctx.extract_header(\{key})"
      }
    Cookie =>
      if p.optional {
        "Ok(ctx.cookie(\{key}))"
      } else {
        "ctx.extract_cookie(\{key})"
      }
    JsonBody => "ctx.extract_json()"
    FormBody => "Ok(@moonapi.FormBody(ctx.body_text()))"
    Dep => "Ok(@moonapi.Dep(ctx))"
    Unknown => "Ok(ctx)"
  }
  (slot, expr)
}

///|
/// Build the closure passed to `route` / `route_stream`.
///
/// Standard `(ctx)` and `(ctx, tasks)` signatures emit the compact one-line
/// closure used by existing generated files. Signatures declaring typed
/// extractor wrappers (`Path[T]`, `Query[T]`, `Header[T]`, `Cookie[T]`,
/// `JsonBody[T]`) emit a static 422-checking wrapper with zero reflection.
fn wrap_handler(
  handler : String,
  params : Array[@gen.Param],
  returns : String?,
) -> String {
  let classified = params.map(classify_param)
  if !has_typed_extractors(classified) {
    let call = if params.length() == 2 {
      "\{handler}(ctx, ctx.background)"
    } else {
      "\{handler}(ctx)"
    }
    let body = if returns is Some(_) &&
      !is_stream_return(returns) &&
      !is_response_return(returns) {
      "@moonapi.reply(\{call})"
    } else {
      call
    }
    return "ctx => \{body}"
  }
  let stmts = []
  let call_args = []
  for i, p in classified {
    let (slot, expr) = extractor_binding(p, i)
    match p.kind {
      Context | Background => call_args.push(expr)
      _ => {
        stmts.push(
          "let \{slot} = match \{expr} { Ok(v) => v; Err(e) => return @moonapi.json(422, @moonapi.validation_error_body(e)) }",
        )
        call_args.push(slot)
      }
    }
  }
  let call = "\{handler}(\{call_args.join(", ")})"
  let body = if returns is Some(_) &&
    !is_stream_return(returns) &&
    !is_response_return(returns) {
    "@moonapi.reply(\{call})"
  } else {
    call
  }
  "ctx => { \{stmts.join("; ")}; \{body} }"
}
