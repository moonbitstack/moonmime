// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "limits resolve merges Preset < Record < Flat via moonknob" {
  let base = @moonmime.Limits::new(parts=50, total_size=4096)
  let (resolved, prov) = @moonmime.Limits::resolve(
    base~,
    parts=10,
    header_bytes=2048,
  )
  assert_eq(resolved.parts, 10)
  assert_eq(resolved.total_size, 4096)
  assert_eq(resolved.header_bytes, 2048)
  assert_eq(resolved.part_size, @moonmime.limits.part_size)
  assert_true(prov.contains("parts"))
}

///|
test "exceeded vs refused error classification and custom multipart kind" {
  let ex : @moonmime.Refused = @moonmime.Total(limit=100, got=120)
  assert_true(ex.is_exceeded())
  assert_eq(ex.http_status(), 413)
  assert_eq(
    ex.to_exceeded(),
    Some(@moonmime.Exceeded::Total(limit=100, got=120)),
  )

  let syn : @moonmime.Refused = @moonmime.Malformed(at=5)
  assert_false(syn.is_exceeded())
  assert_eq(syn.http_status(), 400)
  assert_eq(syn.to_exceeded(), None)

  assert_eq(@moonmime.MultipartKind::of("related"), @moonmime.Related)
  assert_eq(@moonmime.MultipartKind::of("digest"), @moonmime.Custom("digest"))
  assert_eq(@moonmime.Custom("digest").code(), "digest")
}
