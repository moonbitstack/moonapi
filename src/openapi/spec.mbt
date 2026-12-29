///|
fn info_json(info : ApiInfo, version : @schema.OpenApiVersion) -> Json {
  let m : Map[String, Json] = Map([("title", Json(info.title))])
  if info.summary != "" && version is OpenApi31 {
    m["summary"] = Json(info.summary)
  }
  m["version"] = Json(info.api_version)
  if info.description != "" {
    m["description"] = Json(info.description)
  }
  if info.terms_of_service != "" {
    m["termsOfService"] = Json(info.terms_of_service)
  }
  if info.contact is Some(c) {
    let cm : Map[String, Json] = Map([])
    if c.name != "" {
      cm["name"] = Json(c.name)
    }
    if c.url != "" {
      cm["url"] = Json(c.url)
    }
    if c.email != "" {
      cm["email"] = Json(c.email)
    }
    if !cm.is_empty() {
      m["contact"] = Json(cm)
    }
  }
  if info.license is Some(l) {
    let lm : Map[String, Json] = Map([("name", Json(l.name))])
    if l.identifier != "" && version is OpenApi31 {
      lm["identifier"] = Json(l.identifier)
    } else if l.url != "" {
      lm["url"] = Json(l.url)
    }
    m["license"] = Json(lm)
  }
  Json(m)
}

///|
fn server_json(s : Server) -> Json {
  let m : Map[String, Json] = Map([("url", Json(s.url))])
  if s.description != "" {
    m["description"] = Json(s.description)
  }
  Json(m)
}

///|
fn examples_json(examples : Map[String, @endpoint.Example]) -> Json {
  let m : Map[String, Json] = Map([])
  for name, ex in examples {
    m[name] = ex.to_json()
  }
  Json(m)
}

///|
fn param_json(
  p : @endpoint.Param,
  defs : Map[String, Json],
  version : @schema.OpenApiVersion,
) -> Json {
  let m : Map[String, Json] = Map([
    ("name", Json(p.key())),
    ("in", Json(@endpoint.loc_str(p.loc))),
    ("required", Json(p.is_required())),
  ])
  if p.description != "" {
    m["description"] = Json(p.description)
  }
  match version {
    Swagger20 =>
      match scalar_name(p.schema) {
        Some(t) => {
          m["type"] = Json(t)
          merge_into(m, param_facets(p, version))
        }
        None =>
          m["schema"] = param_facets_on(
            @schema.emit_schema(p.schema, defs, version),
            p,
            version,
          )
      }
    _ => {
      m["schema"] = param_facets_on(
        @schema.emit_schema(p.schema, defs, version),
        p,
        version,
      )
      if !p.examples.is_empty() {
        m["examples"] = examples_json(p.examples)
      }
    }
  }
  Json(m)
}

///|
fn param_facets(p : @endpoint.Param, version : @schema.OpenApiVersion) -> Json {
  let empty : Map[String, Json] = Map([])
  param_facets_on(Json(empty), p, version)
}

///|
fn scalar_name(s : @schema.Schema) -> String? {
  match s {
    SStr => Some("string")
    SInt => Some("integer")
    SFloat => Some("number")
    SBool => Some("boolean")
    SNull => Some("null")
    SFormat(base, _) => scalar_name(base)
    SNullable(inner) => scalar_name(inner)
    _ => None
  }
}

///|
fn merge_into(dst : Map[String, Json], src : Json) -> Unit {
  if src is Object(o) {
    for k, v in o {
      dst[k] = v
    }
  }
}

///|
fn security_schemes_json(
  schemes : Array[@security.DeclaredScheme],
  version : @schema.OpenApiVersion,
) -> Map[String, Json] {
  let m : Map[String, Json] = Map([])
  for d in schemes {
    let body = match version {
      Swagger20 => d.kind.to_openapi_20()
      _ => Some(d.kind.to_openapi_3x())
    }
    match body {
      Some(j) =>
        m[d.name] = if d.description != "" {
          @schema.with_description(j, d.description)
        } else {
          j
        }
      None => ()
    }
  }
  m
}

///|
fn security_json(reqs : Array[@security.SecurityRequirement]) -> Json? {
  if reqs.is_empty() {
    return None
  }
  let arr : Array[Json] = []
  for r in reqs {
    arr.push(r.to_json())
  }
  Some(Json(arr))
}

///|
fn param_facets_on(
  j : Json,
  p : @endpoint.Param,
  version : @schema.OpenApiVersion,
) -> Json {
  let with_c = @schema.with_constraints(j, p.constraints, version)
  match p.default {
    Some(d) => @schema.with_key(with_c, "default", d)
    None => with_c
  }
}

///|
fn path_parameters(
  path : String,
  version : @schema.OpenApiVersion,
) -> Array[Json] {
  @route.Pattern::parse(path)
  .params()
  .map(p => path_parameter(p.0, p.1, version))
}

///|
fn path_parameter(
  name : String,
  convertor : @route.Convertor,
  version : @schema.OpenApiVersion,
) -> Json {
  let typed : Map[String, Json] = match convertor {
    Int => { "type": "integer" }
    Float => { "type": "number" }
    Uuid => { "type": "string", "format": "uuid" }
    Str | Path => { "type": "string" }
  }
  let param : Map[String, Json] = {
    "name": Json(name),
    "in": "path",
    "required": true,
  }
  match version {
    Swagger20 =>
      for k, v in typed {
        param[k] = v
      }
    _ => param["schema"] = Json(typed)
  }
  Json(param)
}
