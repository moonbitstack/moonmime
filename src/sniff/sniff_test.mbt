// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "sniff detects core web, image, av, font, archive, and ai signatures" {
  assert_eq(@sniff.sniff(b"<!DOCTYPE HTML><html>"), "text/html")
  assert_eq(@sniff.sniff(b"  <?xml version=\"1.0\"?>"), "text/xml")
  assert_eq(@sniff.sniff(b"%PDF-1.7\n"), "application/pdf")
  assert_eq(@sniff.sniff(b"\x89PNG\r\n\x1A\n\x00\x00\x00\x0D"), "image/png")
  assert_eq(@sniff.sniff(b"\xFF\xD8\xFF\xE0\x00\x10JFIF"), "image/jpeg")
  assert_eq(@sniff.sniff(b"GIF89a\x01\x00"), "image/gif")
  assert_eq(@sniff.sniff(b"RIFF\x12\x34\x56\x78WEBPVP8 "), "image/webp")
  assert_eq(
    @sniff.sniff(b"\x00\x00\x00\x18ftypavif\x00\x00\x00\x00"),
    "image/avif",
  )
  assert_eq(@sniff.sniff(b"\xFF\x0A\x00\x00"), "image/jxl")
  assert_eq(@sniff.sniff(b"BM\x00\x00"), "image/bmp")
  assert_eq(@sniff.sniff(b"\x00\x00\x01\x00"), "image/x-icon")
  assert_eq(@sniff.sniff(b"\x1A\x45\xDF\xA3\x93"), "video/webm")
  assert_eq(@sniff.sniff(b"OggS\x00\x02"), "application/ogg")
  assert_eq(@sniff.sniff(b"RIFF\x00\x00\x00\x00WAVEfmt "), "audio/wave")
  assert_eq(@sniff.sniff(b"fLaC\x00\x00\x00\x22"), "audio/flac")
  assert_eq(@sniff.sniff(b"ID3\x04\x00\x00"), "audio/mpeg")
  assert_eq(@sniff.sniff(b"\x00\x00\x00\x18ftypisom"), "video/mp4")
  assert_eq(@sniff.sniff(b"wOF2\x00\x01\x00\x00"), "font/woff2")
  assert_eq(@sniff.sniff(b"PK\x03\x04\x14\x00"), "application/zip")
  assert_eq(@sniff.sniff(b"\x1F\x8B\x08\x00"), "application/x-gzip")
  assert_eq(@sniff.sniff(b"\x28\xB5\x2F\xFD"), "application/zstd")
  assert_eq(@sniff.sniff(b"\x00asm\x01\x00\x00\x00"), "application/wasm")
  assert_eq(@sniff.sniff(b"GGUF\x03\x00\x00\x00"), "application/x-gguf")
  assert_eq(@sniff.sniff(b"PAR1\x00\x00"), "application/vnd.apache.parquet")
}

///|
test "nosniff suppresses html elevation and text/plain stays safe" {
  let html = b"<!DOCTYPE html><script>alert(1)</script>"
  assert_eq(
    @sniff.sniff(html, supplied="text/plain", no_sniff=true),
    "text/plain",
  )
  assert_eq(@sniff.sniff(html, supplied="text/plain"), "text/plain")
  assert_eq(
    @sniff.sniff(b"\x89PNG\r\n\x1A\n", no_sniff=true),
    "application/octet-stream",
  )
  assert_eq(@sniff.is_binary_data(b"hello world"), false)
  assert_eq(@sniff.is_binary_data(b"hello\x00world"), true)
}
