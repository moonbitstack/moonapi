///|
/// Build the app's OpenAPI document as a `Json` value, walking this app's routes
/// and every mounted sub-app's routes into paths, methods and operations.
pub fn App::openapi(
  self : App,
  version~ : @schema.OpenApiVersion = OpenApi31,
  title? : String,
  summary? : String,
  api_version? : String,
  description? : String,
  terms_of_service? : String,
  contact? : @openapi.Contact?,
  license? : @openapi.License?,
  servers? : Array[@openapi.Server],
  tags? : Array[@openapi.Tag],
  external_docs? : @openapi.ExternalDocs?,
) -> Json {
  let cur = self.info
  let info : @openapi.ApiInfo = {
    title: title.unwrap_or(cur.title),
    summary: summary.unwrap_or(cur.summary),
    api_version: api_version.unwrap_or(cur.api_version),
    description: description.unwrap_or(cur.description),
    terms_of_service: terms_of_service.unwrap_or(cur.terms_of_service),
    contact: contact.unwrap_or(cur.contact),
    license: license.unwrap_or(cur.license),
    servers: servers.unwrap_or(cur.servers),
    tags: tags.unwrap_or(cur.tags),
    external_docs: external_docs.unwrap_or(cur.external_docs),
  }
  let all_routes : Array[(String, @route.Route)] = []
  self.collect_routes("", all_routes)
  let declared : Array[@route.Route] = []
  self.collect_webhooks(declared, Map([]))
  let schemes : Array[@security.DeclaredScheme] = []
  self.collect_security_schemes(schemes, Map([]))
  @openapi.emit(all_routes, declared, schemes, info, version~)
}

///|
/// The app's OpenAPI / Swagger document for `version`, stringified.
pub fn App::openapi_json(
  self : App,
  version~ : @schema.OpenApiVersion = OpenApi31,
) -> String {
  @moonjson.dumps(self.openapi(version~), indent=2)
}

///|
fn App::collect_routes(
  self : App,
  prefix : String,
  out : Array[(String, @route.Route)],
) -> Unit {
  for route in self.router.routes {
    out.push((@route.join_prefix(prefix, route.path), route))
  }
  for entry in self.mounts {
    if entry.1 is Sub(sub) {
      sub.collect_routes(@route.join_prefix(prefix, entry.0), out)
    }
  }
}

///|
fn App::collect_webhooks(
  self : App,
  out : Array[@route.Route],
  seen : Map[String, Bool],
) -> Unit {
  for route in self.webhooks.routes {
    if !seen.contains(route.path) {
      seen[route.path] = true
      out.push(route)
    }
  }
  for entry in self.mounts {
    if entry.1 is Sub(sub) {
      sub.collect_webhooks(out, seen)
    }
  }
}

///|
fn App::collect_security_schemes(
  self : App,
  out : Array[@security.DeclaredScheme],
  seen : Map[String, Bool],
) -> Unit {
  for d in self.security_schemes {
    if !seen.contains(d.name) {
      seen[d.name] = true
      out.push(d)
    }
  }
  for entry in self.mounts {
    if entry.1 is Sub(sub) {
      sub.collect_security_schemes(out, seen)
    }
  }
}
