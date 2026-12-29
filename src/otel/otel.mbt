///|
/// Extracted W3C trace context & route-template span descriptor.
pub(all) struct RouteTrace {
  route_template : String
  http_method : String
  extracted : @propagate.Extracted
}

///|
/// Extract W3C `traceparent` / `tracestate` / `baggage` headers for a request
/// and bind them to a low-cardinality route template (e.g. `GET /orders/{id}`).
pub fn start_route_trace(
  http_method : String,
  route_template : String,
  headers : Array[(String, String)],
) -> RouteTrace {
  { route_template, http_method, extracted: @propagate.extract(headers), }
}

///|
/// Canonical low-cardinality OpenTelemetry span name (`METHOD /template`).
pub fn RouteTrace::span_name(self : RouteTrace) -> String {
  self.http_method + " " + self.route_template
}

///|
/// Inject the extracted W3C trace context headers onto outgoing headers.
pub fn RouteTrace::inject(
  self : RouteTrace,
  headers : Array[(String, String)],
) -> Array[(String, String)] {
  @propagate.inject(headers, self.extracted)
}
