///|
test "problem details error classification and content negotiation" {
  let p422 = ProblemDetails::new(422, "Validation Failed", detail="bad input")
  assert_eq(p422.error_class(), @moonward.Refused)
  let p429 = ProblemDetails::new(429, "Too Many Requests")
  assert_eq(p429.error_class(), @moonward.Exceeded)
  let p500 = ProblemDetails::new(500, "Server Error")
  assert_eq(p500.error_class(), @moonward.Broken)
  assert_true(prefers_problem_json("application/problem+json, */*;q=0.1"))
  assert_false(prefers_problem_json("application/json"))
  let resp = p422.to_response()
  assert_eq(resp.status, 422)
}
