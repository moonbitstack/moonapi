///|
/// Emit an OpenAPI / Swagger document as a `Json` value from collected routes,
/// webhooks, info metadata, and declared security schemes.
pub fn emit(
  routes : Array[(String, @route.Route)],
  webhooks : Array[@route.Route],
  schemes : Array[@security.DeclaredScheme],
  info : ApiInfo,
  version~ : @schema.OpenApiVersion = OpenApi31,
) -> Json {
  let paths : Map[String, Json] = Map([])
  let defs : Map[String, Json] = Map([])
  for entry in routes {
    let (full_path, route) = entry
    guard route.include_in_schema &&
      operation_key(route.verb, version) is Some(key) else {
      continue
    }
    add_operation(
      paths,
      path_template(full_path),
      key,
      operation(route, full_path, defs, version, path_params=true),
    )
  }
  let hooks : Map[String, Json] = Map([])
  if version is OpenApi31 {
    for route in webhooks {
      guard route.include_in_schema &&
        operation_key(route.verb, version) is Some(key) else {
        continue
      }
      add_operation(
        hooks,
        route.path,
        key,
        operation(route, route.path, defs, version, path_params=false),
      )
    }
  }
  let (root_key, version_str) = version_field(version)
  let doc : Map[String, Json] = Map([
    (root_key, Json(version_str)),
    ("info", info_json(info, version)),
    ("paths", Json(paths)),
  ])
  if !info.servers.is_empty() && !(version is Swagger20) {
    doc["servers"] = Json(info.servers.map(server_json))
  }
  if !hooks.is_empty() {
    doc["webhooks"] = Json(hooks)
  }
  let rendered = security_schemes_json(schemes, version)
  let has_schemes = !rendered.is_empty()
  match version {
    Swagger20 => {
      if !defs.is_empty() {
        doc["definitions"] = Json(defs)
      }
      if has_schemes {
        doc["securityDefinitions"] = Json(rendered)
      }
    }
    _ =>
      if !defs.is_empty() || has_schemes {
        let comp : Map[String, Json] = Map([])
        if !defs.is_empty() {
          comp["schemas"] = Json(defs)
        }
        if has_schemes {
          comp["securitySchemes"] = Json(rendered)
        }
        doc["components"] = Json(comp)
      }
  }
  if !info.tags.is_empty() {
    doc["tags"] = Json(info.tags.map(t => t.to_json()))
  }
  if info.external_docs is Some(d) {
    doc["externalDocs"] = d.to_json()
  }
  Json(doc)
}

///|
/// Emit an OpenAPI / Swagger document as a pretty-printed JSON string.
pub fn emit_json(
  routes : Array[(String, @route.Route)],
  webhooks : Array[@route.Route],
  schemes : Array[@security.DeclaredScheme],
  info : ApiInfo,
  version~ : @schema.OpenApiVersion = OpenApi31,
) -> String {
  @moonjson.dumps(emit(routes, webhooks, schemes, info, version~), indent=2)
}

///|
fn add_operation(
  paths : Map[String, Json],
  path : String,
  key : String,
  op : Json,
) -> Unit {
  let item = match paths.get(path) {
    Some(Object(m)) => m
    _ => Map([])
  }
  item[key] = op
  paths[path] = Json(item)
}

///|
fn version_field(v : @schema.OpenApiVersion) -> (String, String) {
  match v {
    Swagger20 => ("swagger", "2.0")
    OpenApi30 => ("openapi", "3.0.3")
    OpenApi31 => ("openapi", "3.1.0")
  }
}

///|
fn path_template(path : String) -> String {
  let rendered = @route.Pattern::parse(path).template()
  if rendered == "" {
    "/"
  } else {
    rendered
  }
}

///|
fn operation_key(
  m : @route.Method,
  version : @schema.OpenApiVersion,
) -> String? {
  match m {
    Connect | Other(_) => None
    Trace if version is Swagger20 => None
    m => Some(m.name().to_lower())
  }
}
