// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "media type suffix, tree, and bracket alias" {
  let mt = @moonmime.MediaType::parse(
    "application/vnd.api+json; version=2; Charset=\"utf-8\"",
  ).unwrap()
  assert_eq(mt.suffix(), Some("json"))
  assert_eq(mt.tree(), Some("vnd"))
  assert_eq(mt["version"], Some("2"))
  assert_eq(mt["CHARSET"], Some("utf-8"))
  assert_eq(@moonmime.media_type("text/plain").suffix(), None)
  assert_eq(@moonmime.media_type("text/plain").tree(), None)
  assert_eq(@moonmime.media_type("image/svg+xml").suffix(), Some("xml"))
  assert_eq(@moonmime.media_type("text/prs.lines.tag").tree(), Some("prs"))
}

///|
test "rfc9110 accept parsing and content negotiation" {
  let items = @moonmime.parse_accept(
    "text/html, application/xhtml+xml, application/xml;q=0.9, */*;q=0.8",
  )
  assert_eq(items.length(), 4)
  assert_eq(items[0].q, 1000)
  assert_eq(items[0].range.essence, "text/html")
  assert_eq(items[2].q, 900)
  assert_eq(items[3].q, 800)

  let chosen = @moonmime.negotiate(
    "text/html, application/xhtml+xml, application/xml;q=0.9, */*;q=0.8",
    ["application/json", "application/xml", "text/html"],
  )
  assert_eq(chosen.unwrap().essence, "text/html")

  let fallback = @moonmime.negotiate(
    "text/html;q=0, application/json;q=0.5, */*;q=0.8",
    ["text/html", "application/json", "text/plain"],
  )
  // text/html is explicitly refused (q=0); text/plain matches */* (q=0.8) > json (q=0.5).
  assert_eq(fallback.unwrap().essence, "text/plain")

  let none_match = @moonmime.negotiate("image/png;q=0", ["image/png"])
  assert_eq(none_match, None)
}
