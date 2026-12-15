// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Returns the raw `Accept-Language` header value from the incoming request,
/// or `""` when absent.
pub fn Context::accept_language(self : Context) -> String {
  for pair in self.request.headers {
    if pair.0.to_lower() == "accept-language" {
      return pair.1
    }
  }
  ""
}

///|
/// Negotiates the best matching `@mooni18n.Locale` from the request's
/// `Accept-Language` header against `supported`, falling back to `fallback`.
pub fn Context::negotiate_locale(
  self : Context,
  supported : ArrayView[@mooni18n.Locale],
  fallback : @mooni18n.Locale,
) -> @mooni18n.Locale {
  @mooni18n.negotiate_locale(self.accept_language(), supported, fallback)
}

///|
fn lookup_ctx_msg(
  catalog : &@mooni18n.Catalog,
  locale : @mooni18n.Locale,
  fallback : @mooni18n.Locale,
  key : String,
  count : Int32?,
) -> String {
  match count {
    Some(n) => {
      let cat = @mooni18n.cardinal(locale, n)
      match catalog.lookup_plural(locale, key, cat) {
        Some(hit) => hit
        None =>
          match catalog.lookup(locale, key) {
            Some(hit) => hit
            None => {
              let fb_cat = @mooni18n.cardinal(fallback, n)
              match catalog.lookup_plural(fallback, key, fb_cat) {
                Some(hit) => hit
                None => catalog.lookup(fallback, key).unwrap_or(key)
              }
            }
          }
      }
    }
    None =>
      match catalog.lookup(locale, key) {
        Some(hit) => hit
        None => catalog.lookup(fallback, key).unwrap_or(key)
      }
  }
}

///|
/// Negotiates the request locale and formats `key` from `catalog` (falling back
/// to `fallback` then `key`) with `@mooni18n.format_icu`.
pub fn Context::localize(
  self : Context,
  catalog : &@mooni18n.Catalog,
  supported : ArrayView[@mooni18n.Locale],
  fallback : @mooni18n.Locale,
  key : String,
  args~ : Map[String, String] = Map([]),
  count~ : Int32? = None,
) -> String {
  let loc = self.negotiate_locale(supported, fallback)
  let tpl = lookup_ctx_msg(catalog, loc, fallback, key, count)
  let merged : Map[String, String] = Map([])
  for k, v in args {
    merged[k] = v
  }
  match count {
    Some(n) => if !merged.contains("count") { merged["count"] = n.to_string() }
    None => ()
  }
  @mooni18n.format_icu(loc, tpl, merged, count~)
}
