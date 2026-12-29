///|
fn operation(
  route : @route.Route,
  full_path : String,
  defs : Map[String, Json],
  version : @schema.OpenApiVersion,
  path_params~ : Bool,
) -> Json {
  let op : Map[String, Json] = Map([])
  if route.summary != "" {
    op["summary"] = Json(route.summary)
  }
  if route.description != "" {
    op["description"] = Json(route.description)
  }
  if !route.tags.is_empty() {
    op["tags"] = Json(route.tags)
  }
  if route.deprecated {
    op["deprecated"] = Json(true)
  }
  if route.operation_id != "" {
    op["operationId"] = Json(route.operation_id)
  }
  let ok_status = route.status_code.unwrap_or(200)
  let ok_media = route.response_class.media_type()
  match route.endpoint {
    Some(ep) => emit_endpoint(op, ep, defs, version, ok_status, ok_media)
    None => {
      let params = if path_params {
        path_parameters(full_path, version)
      } else {
        []
      }
      if params.length() > 0 {
        op["parameters"] = Json(params)
      }
      let responses : Map[String, Json] = Map([
        (
          ok_status.to_string(),
          response_json(
            @endpoint.ResponseSpec::new(ok_status),
            defs,
            version,
            media_type=ok_media,
          ),
        ),
      ])
      op["responses"] = Json(responses)
    }
  }
  if version is Swagger20 && ok_media != "application/json" {
    op["produces"] = Json([ok_media])
  }
  if !route.responses.is_empty() {
    let responses : Map[String, Json] = match op.get("responses") {
      Some(Object(m)) => m
      _ => Map([])
    }
    for rs in route.responses {
      responses[rs.status.to_string()] = response_json(
        rs,
        defs,
        version,
        media_type=if rs.status == ok_status {
          ok_media
        } else {
          "application/json"
        },
      )
    }
    op["responses"] = Json(responses)
  }
  match security_json(route.security) {
    Some(s) => op["security"] = s
    None => ()
  }
  if !route.callbacks.is_empty() && !(version is Swagger20) {
    let callbacks : Map[String, Json] = Map([])
    for cb in route.callbacks {
      guard cb.include_in_schema && operation_key(cb.verb, version) is Some(key) else {
        continue
      }
      let name = if cb.name == "" { cb.path } else { cb.name }
      let item = match callbacks.get(name) {
        Some(Object(m)) => m
        _ => Map([])
      }
      add_operation(
        item,
        cb.path,
        key,
        operation(cb, cb.path, defs, version, path_params=false),
      )
      callbacks[name] = Json(item)
    }
    if !callbacks.is_empty() {
      op["callbacks"] = Json(callbacks)
    }
  }
  if route.openapi_extra is Some(Object(extra)) {
    for k, v in extra {
      op[k] = v
    }
  }
  Json(op)
}

///|
fn emit_endpoint(
  op : Map[String, Json],
  ep : @endpoint.Endpoint,
  defs : Map[String, Json],
  version : @schema.OpenApiVersion,
  ok_status : Int32,
  ok_media : String,
) -> Unit {
  let params : Array[Json] = []
  for p in ep.params {
    params.push(param_json(p, defs, version))
  }
  if params.length() > 0 {
    op["parameters"] = Json(params)
  }
  match ep.request_body {
    Some(body) =>
      attach_request_body(
        op,
        body,
        ep.request_required,
        ep.request_examples,
        defs,
        version,
      )
    None => ()
  }
  let specs = if ep.responses.length() > 0 {
    ep.responses
  } else {
    [@endpoint.ResponseSpec::new(ok_status)]
  }
  let responses : Map[String, Json] = Map([])
  for rs in specs {
    responses[rs.status.to_string()] = response_json(
      rs,
      defs,
      version,
      media_type=if rs.status == ok_status {
        ok_media
      } else {
        "application/json"
      },
    )
  }
  op["responses"] = Json(responses)
}

///|
fn attach_request_body(
  op : Map[String, Json],
  body : @schema.Schema,
  required : Bool,
  examples : Map[String, @endpoint.Example],
  defs : Map[String, Json],
  version : @schema.OpenApiVersion,
) -> Unit {
  match version {
    Swagger20 => {
      let bp : Map[String, Json] = Map([
        ("name", Json("body")),
        ("in", Json("body")),
        ("required", Json(required)),
        ("schema", @schema.emit_schema(body, defs, version)),
      ])
      let existing : Array[Json] = match op.get("parameters") {
        Some(Array(a)) => a
        _ => []
      }
      existing.push(Json(bp))
      op["parameters"] = Json(existing)
    }
    _ => {
      let media : Map[String, Json] = Map([
        ("schema", @schema.emit_schema(body, defs, version)),
      ])
      if !examples.is_empty() {
        media["examples"] = examples_json(examples)
      }
      let content : Map[String, Json] = Map([("application/json", Json(media))])
      let rb : Map[String, Json] = Map([
        ("required", Json(required)),
        ("content", Json(content)),
      ])
      op["requestBody"] = Json(rb)
    }
  }
}

///|
fn response_json(
  rs : @endpoint.ResponseSpec,
  defs : Map[String, Json],
  version : @schema.OpenApiVersion,
  media_type~ : String = "application/json",
) -> Json {
  let m : Map[String, Json] = Map([("description", Json(rs.description))])
  match version {
    Swagger20 => {
      if rs.body is Some(body) {
        m["schema"] = @schema.emit_schema(body, defs, version)
      }
      if rs.examples.values().find_first(ex => ex.value is Some(_))
        is Some({ value: Some(v), .. }) {
        m["examples"] = Json({ "application/json": v })
      }
    }
    _ => {
      let media : Map[String, Json] = Map([])
      if rs.body is Some(body) {
        media["schema"] = @schema.emit_schema(body, defs, version)
      }
      if !rs.examples.is_empty() {
        media["examples"] = examples_json(rs.examples)
      }
      if !media.is_empty() || media_type != "application/json" {
        m["content"] = Json(Map([(media_type, Json(media))]))
      }
    }
  }
  Json(m)
}
