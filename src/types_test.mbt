// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "an extension names a media type" {
  let cases = [
    ("factura.pdf", "application/pdf"),
    ("foto.JPEG", "image/jpeg"),
    ("page.html", "text/html"),
    ("notes.md", "text/markdown"),
    ("data.json", "application/json"),
    ("config.yaml", "application/yaml"),
    ("archive.zip", "application/zip"),
    ("module.wasm", "application/wasm"),
    ("icon.svg", "image/svg+xml"),
    ("mariachi.mp3", "audio/mpeg"),
    ("clip.mp4", "video/mp4"),
  ]
  for case in cases {
    let (name, want) = case
    assert_eq(@moonmime.guess_type(name[:]), want)
  }
}

///|
test "an unknown extension is bytes" {
  for name in ["a.unheard-of", "no-extension", "", ".", "trailing."] {
    assert_eq(@moonmime.guess_type(name[:]), @moonmime.fallback)
  }
  assert_eq(@moonmime.fallback, "application/octet-stream")
  // The last dot wins, so a compound extension resolves on its tail.
  assert_eq(@moonmime.guess_type("archive.tar.gz"[:]), "application/gzip")
  assert_eq(@moonmime.guess_type("a.b.c.png"[:]), "image/png")
}

///|
test "a type names its common extension" {
  assert_eq(@moonmime.guess_extension("text/html"), Some(".html"))
  assert_eq(@moonmime.guess_extension("image/jpeg"), Some(".jpg"))
  assert_eq(@moonmime.guess_extension("application/json"), Some(".json"))
  assert_eq(@moonmime.guess_extension("application/unheard-of"), None)
  // Parameters are ignored.
  assert_eq(
    @moonmime.guess_extension("text/plain; charset=utf-8"),
    Some(".txt"),
  )
  assert_eq(@moonmime.guess_extensions("text/html"), [".html", ".htm"])
  assert_eq(@moonmime.guess_extensions("text/javascript; charset=utf-8"), [
    ".js", ".mjs", ".cjs",
  ])
  assert_eq(@moonmime.guess_extensions("image/jpeg"), [".jpg", ".jpeg", ".jpe"])
  assert_eq(@moonmime.guess_extensions("application/unheard-of"), [])
}

///|
test "modern extensions and immutable MimeDb overlay" {
  assert_eq(@moonmime.guess_type("index.cjs"), "text/javascript")
  assert_eq(
    @moonmime.guess_type("data.parquet"),
    "application/vnd.apache.parquet",
  )
  assert_eq(@moonmime.guess_type("weights.gguf"), "application/x-gguf")
  assert_eq(@moonmime.guess_type("model.onnx"), "application/x-onnx")
  let base = @moonmime.MimeDb::default()
  let custom = base.with_type(".mbt", "text/x-moonbit")
  assert_eq(base.guess_type("main.mbt"), @moonmime.fallback)
  assert_eq(custom.guess_type("main.mbt"), "text/x-moonbit")
  assert_eq(custom.guess_extension("text/x-moonbit"), Some(".mbt"))
  assert_eq(custom.contains("mbt"), true)
  assert_eq(base.contains("mbt"), false)
}
