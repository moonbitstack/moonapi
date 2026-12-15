// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "Context negotiates Accept-Language and localizes pluralized messages" {
  let en = @mooni18n.Locale::parse("en-US")
  let zh = @mooni18n.Locale::parse("zh-CN")
  let cat = @mooni18n.MapCatalog::new()
  cat.insert(en, "not_found", "Resource {id} not found")
  cat.insert(zh, "not_found", "未找到资源 {id}")
  cat.insert(en, "en_only", "Default English")
  cat.insert_plural(
    en,
    "errors",
    @mooni18n.PluralCategory::One,
    "{count} error",
  )
  cat.insert_plural(
    en,
    "errors",
    @mooni18n.PluralCategory::Other,
    "{count} errors",
  )
  cat.insert_plural(
    zh,
    "errors",
    @mooni18n.PluralCategory::Other,
    "{count} 个错误",
  )

  let req_zh : @moonasgi.Request = {
    http_method: "GET",
    path: "/items/42",
    query_string: b"",
    headers: [("Accept-Language", "fr-FR;q=0.5, zh-CN;q=0.9")],
    body: b"",
  }
  let ctx_zh = Context::new(req_zh, params=Map([]))
  assert_eq(ctx_zh.negotiate_locale([en, zh], en).to_tag(), "zh-CN")
  assert_eq(
    ctx_zh.localize(cat, [en, zh], en, "not_found", args=Map([("id", "42")])),
    "未找到资源 42",
  )
  assert_eq(
    ctx_zh.localize(cat, [en, zh], en, "errors", count=Some(3)),
    "3 个错误",
  )
  assert_eq(ctx_zh.localize(cat, [en, zh], en, "en_only"), "Default English")
  assert_eq(ctx_zh.localize(cat, [en, zh], en, "raw.key"), "raw.key")

  let ctx_none = Context::new(mkreq_full("GET", "/"), params=Map([]))
  assert_eq(ctx_none.negotiate_locale([en, zh], en).to_tag(), "en-US")
  assert_eq(
    ctx_none.localize(cat, [en, zh], en, "errors", count=Some(1)),
    "1 error",
  )
}
