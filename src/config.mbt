///|
/// How error bodies are serialized by default.
#derive(Eq, Debug)
pub(all) enum ErrorFormat {
  Detail
  Problem
}

///|
/// Application-level configuration resolved via `@moonknob` (`Preset < Base < Flat`).
#derive(Eq, Debug)
pub(all) struct AppConfig {
  redirect_slashes : Bool
  error_format : ErrorFormat
  max_body_bytes : Int32
  strict_content_type : Bool
  secure_headers : Bool
}

///|
pub fn AppConfig::default() -> AppConfig {
  {
    redirect_slashes: true,
    error_format: Detail,
    max_body_bytes: 1 << 20,
    strict_content_type: false,
    secure_headers: false,
  }
}

///|
/// Resolve an `AppConfig` by merging optional `preset`, `base`, and flat overrides.
pub fn AppConfig::resolve(
  preset? : AppConfig,
  base? : AppConfig,
  redirect_slashes? : Bool,
  error_format? : ErrorFormat,
  max_body_bytes? : Int32,
  strict_content_type? : Bool,
  secure_headers? : Bool,
  wins~ : @moonknob.Wins = Extra,
) -> AppConfig {
  let seed = preset.unwrap_or_else(AppConfig::default)
  let base_cfg = match base {
    Some(b) =>
      match wins {
        Base => seed
        Extra => b
      }
    None => seed
  }
  {
    redirect_slashes: redirect_slashes.unwrap_or(base_cfg.redirect_slashes),
    error_format: error_format.unwrap_or(base_cfg.error_format),
    max_body_bytes: max_body_bytes.unwrap_or(base_cfg.max_body_bytes),
    strict_content_type: strict_content_type.unwrap_or(
      base_cfg.strict_content_type,
    ),
    secure_headers: secure_headers.unwrap_or(base_cfg.secure_headers),
  }
}

///|
/// Default OWASP baseline security headers when `secure_headers` is enabled.
pub fn default_security_headers() -> Array[(String, String)] {
  [
    ("x-content-type-options", "nosniff"),
    ("x-frame-options", "DENY"),
    ("referrer-policy", "strict-origin-when-cross-origin"),
  ]
}
