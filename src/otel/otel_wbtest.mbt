///|
test "route trace uses low cardinality template span name" {
  let t = start_route_trace("GET", "/orders/{id}", [
    ("traceparent", "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"),
  ])
  assert_eq(t.span_name(), "GET /orders/{id}")
  let out = t.inject([])
  assert_true(out.iter().any(h => h.0.to_lower() == "traceparent"))
}
