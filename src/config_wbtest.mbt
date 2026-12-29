///|
test "app config resolves preset base and flat overrides" {
  let preset = AppConfig::default()
  let base = AppConfig::resolve(
    preset~,
    redirect_slashes=false,
    error_format=Problem,
  )
  assert_false(base.redirect_slashes)
  assert_eq(base.error_format, Problem)
  let flat = AppConfig::resolve(
    preset~,
    base~,
    strict_content_type=true,
    secure_headers=true,
  )
  assert_false(flat.redirect_slashes)
  assert_true(flat.strict_content_type)
  assert_true(flat.secure_headers)
  assert_true(default_security_headers().length() == 3)
}
