// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "parse a disposition" {
  let d = @moonmime.Disposition::parse(
    "form-data; name=\"file\"; filename=\"a.txt\"",
  )
  assert_eq(d.kind, "form-data")
  assert_eq(d.param("name"), Some("file"))
  assert_eq(d.filename(), Some("a.txt"))
}

///|
test "filename star wins over filename" {
  let d = @moonmime.Disposition::parse(
    "attachment; filename=\"fallback.txt\"; filename*=utf-8''r%C3%A9sum%C3%A9.txt",
  )
  assert_eq(d.filename(), Some("résumé.txt"))
}

///|
test "a non-utf-8 filename star falls back" {
  let d = @moonmime.Disposition::parse(
    "attachment; filename=\"plain.txt\"; filename*=iso-8859-1''x",
  )
  assert_eq(d.filename(), Some("plain.txt"))
}

///|
test "a plain name is quoted as it is" {
  assert_eq(
    @moonmime.content_disposition("report.pdf"[:]),
    "attachment; filename=\"report.pdf\"",
  )
  assert_eq(
    @moonmime.content_disposition("report.pdf"[:], inline=true),
    "inline; filename=\"report.pdf\"",
  )
}

///|
test "a name that cannot be quoted goes out with fallback and filename star" {
  let cases = [
    ("résumé.pdf", "filename=\"r_sum_.pdf\"; filename*=utf-8''"),
    ("say \"hi\".txt", "filename=\"say _hi_.txt\"; filename*=utf-8''"),
    ("one\ntwo.txt", "filename=\"one_two.txt\"; filename*=utf-8''"),
  ]
  for case in cases {
    let (name, want_prefix) = case
    let got = @moonmime.content_disposition(name[:])
    assert_true(got.contains(want_prefix))
    let parsed = @moonmime.Disposition::parse(got[:])
    assert_eq(parsed.filename(), Some(name))
  }
  // A space and a path separator stay quoted: they are ASCII and break nothing.
  assert_eq(
    @moonmime.content_disposition("my report.pdf"[:]),
    "attachment; filename=\"my report.pdf\"",
  )
  assert_eq(
    @moonmime.content_disposition("a/b.txt"[:]),
    "attachment; filename=\"a/b.txt\"",
  )
}

///|
test "rfc2231 multi-segment continuation is reassembled" {
  let d = @moonmime.Disposition::parse(
    "attachment; filename*0*=utf-8''r%C3%A9sum; filename*1*=%C3%A9%20final.pdf",
  )
  assert_eq(d.filename(), Some("résumé final.pdf"))
  assert_eq(d["FILENAME*"], Some("utf-8''r%C3%A9sum%C3%A9%20final.pdf"))
  let plain = @moonmime.Disposition::parse(
    "attachment; filename*1=bar.txt; filename*0=foo_",
  )
  assert_eq(plain.filename(), Some("foo_bar.txt"))
}
