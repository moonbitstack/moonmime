// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Whether `data` matches `pattern` under `mask`, optionally skipping leading
/// ASCII whitespace (0x09, 0x0A, 0x0C, 0x0D, 0x20).
fn matches_mask(
  data : BytesView,
  mask : Bytes,
  pattern : Bytes,
  skip_ws~ : Bool = false,
) -> Bool {
  if mask.length() != pattern.length() {
    return false
  }
  let mut i = 0
  if skip_ws {
    while i < data.length() && is_ws_byte(data[i].to_int()) {
      i = i + 1
    }
  }
  if data.length() - i < pattern.length() {
    return false
  }
  for j = 0; j < pattern.length(); j = j + 1 {
    if (data[i + j].to_int() & mask[j].to_int()) != pattern[j].to_int() {
      return false
    }
  }
  true
}

///|
fn starts_with(data : BytesView, pat : Bytes) -> Bool {
  if data.length() < pat.length() {
    return false
  }
  for i = 0; i < pat.length(); i = i + 1 {
    if data[i] != pat[i] {
      return false
    }
  }
  true
}

///|
fn is_ws_byte(b : Int32) -> Bool {
  b == 0x09 || b == 0x0A || b == 0x0C || b == 0x0D || b == 0x20
}

///|
/// Tag-terminating byte per WHATWG mimesniff §7.1: space or `>`.
fn is_tag_end(b : Int32) -> Bool {
  b == 0x20 || b == 0x3E
}

///|
/// Match an HTML tag signature case-insensitively with a required tag-end byte.
fn match_html_tag(data : BytesView, offset : Int32, tag : Bytes) -> Bool {
  let end = offset + tag.length()
  if end >= data.length() {
    return false
  }
  for j = 0; j < tag.length(); j = j + 1 {
    let b = data[offset + j].to_int()
    let p = tag[j].to_int()
    let lo = if b >= 0x41 && b <= 0x5A { b + 32 } else { b }
    if lo != p {
      return false
    }
  }
  is_tag_end(data[end].to_int())
}

///|
/// Match WHATWG §7.1 image type signatures.
fn match_image(data : BytesView) -> String? {
  // ICO: 00 00 01 00
  if starts_with(data, b"\x00\x00\x01\x00") {
    return Some("image/x-icon")
  }
  // CUR: 00 00 02 00
  if starts_with(data, b"\x00\x00\x02\x00") {
    return Some("image/x-icon")
  }
  // BMP: "BM"
  if starts_with(data, b"BM") {
    return Some("image/bmp")
  }
  // GIF87a / GIF89a
  if starts_with(data, b"GIF87a") || starts_with(data, b"GIF89a") {
    return Some("image/gif")
  }
  // WebP: RIFF????WEBP
  if matches_mask(
      data, b"\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF\xFF\xFF", b"RIFF\x00\x00\x00\x00WEBPVP",
    ) ||
    matches_mask(
      data, b"\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF", b"RIFF\x00\x00\x00\x00WEBP",
    ) {
    return Some("image/webp")
  }
  // PNG
  if starts_with(data, b"\x89PNG\r\n\x1A\n") {
    return Some("image/png")
  }
  // JPEG
  if starts_with(data, b"\xFF\xD8\xFF") {
    return Some("image/jpeg")
  }
  // TIFF little/big endian
  if starts_with(data, b"II*\x00") || starts_with(data, b"MM\x00*") {
    return Some("image/tiff")
  }
  // JPEG XL codestream or container
  if starts_with(data, b"\xFF\x0A") ||
    starts_with(data, b"\x00\x00\x00\x0CJXL \r\n\x87\n") {
    return Some("image/jxl")
  }
  // AVIF via ISO BMFF ftyp box
  if data.length() >= 12 &&
    data[4] == b'f' &&
    data[5] == b't' &&
    data[6] == b'y' &&
    data[7] == b'p' {
    let brand_ok = (
        data[8] == b'a' &&
        data[9] == b'v' &&
        data[10] == b'i' &&
        (data[11] == b'f' || data[11] == b's')
      ) ||
      (
        data[8] == b'm' &&
        data[9] == b'i' &&
        data[10] == b'f' &&
        data[11] == b'1' &&
        has_ftyp_brand(data, b"avif")
      )
    if brand_ok {
      return Some("image/avif")
    }
  }
  None
}

///|
fn has_ftyp_brand(data : BytesView, brand : Bytes) -> Bool {
  if data.length() < 16 {
    return false
  }
  let box_size = (data[0].to_int() << 24) |
    (data[1].to_int() << 16) |
    (data[2].to_int() << 8) |
    data[3].to_int()
  let limit = if box_size > 0 && box_size < data.length() {
    box_size
  } else {
    data.length()
  }
  let mut pos = 16
  while pos + 4 <= limit {
    if data[pos] == brand[0] &&
      data[pos + 1] == brand[1] &&
      data[pos + 2] == brand[2] &&
      data[pos + 3] == brand[3] {
      return true
    }
    pos = pos + 4
  }
  false
}

///|
/// Match WHATWG §6.2 audio/video signatures.
fn match_audio_video(data : BytesView) -> String? {
  // WebM / Matroska EBML header
  if starts_with(data, b"\x1A\x45\xDF\xA3") {
    return Some("video/webm")
  }
  // Ogg
  if starts_with(data, b"OggS\x00") {
    return Some("application/ogg")
  }
  // WAVE
  if matches_mask(
      data, b"\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF", b"RIFF\x00\x00\x00\x00WAVE",
    ) {
    return Some("audio/wave")
  }
  // AVI
  if matches_mask(
      data, b"\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF", b"RIFF\x00\x00\x00\x00AVI ",
    ) {
    return Some("video/avi")
  }
  // FLAC
  if starts_with(data, b"fLaC") {
    return Some("audio/flac")
  }
  // MP3 with ID3v2 tag
  if starts_with(data, b"ID3") {
    return Some("audio/mpeg")
  }
  // MP3 frame sync (11 set bits)
  if data.length() >= 2 &&
    data[0] == b'\xFF' &&
    (data[1].to_int() & 0xE0) == 0xE0 {
    return Some("audio/mpeg")
  }
  // MIDI
  if starts_with(data, b"MThd\x00\x00\x00\x06") {
    return Some("audio/midi")
  }
  // MP4 / ISO BMFF ftyp box
  if data.length() >= 12 &&
    data[4] == b'f' &&
    data[5] == b't' &&
    data[6] == b'y' &&
    data[7] == b'p' {
    return Some("video/mp4")
  }
  None
}

///|
/// Match WHATWG §6.3 font signatures.
fn match_font(data : BytesView) -> String? {
  if starts_with(data, b"wOFF") {
    return Some("font/woff")
  }
  if starts_with(data, b"wOF2") {
    return Some("font/woff2")
  }
  if starts_with(data, b"\x00\x01\x00\x00") {
    return Some("font/ttf")
  }
  if starts_with(data, b"OTTO") {
    return Some("font/otf")
  }
  if matches_mask(
      data, b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xFF\xFF",
      b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00LP",
    ) {
    return Some("application/vnd.ms-fontobject")
  }
  None
}

///|
/// Match archive, binary runtime, and modern AI/data container signatures.
fn match_archive_or_data(data : BytesView) -> String? {
  if starts_with(data, b"\x1F\x8B\x08") {
    return Some("application/x-gzip")
  }
  if starts_with(data, b"PK\x03\x04") {
    return Some("application/zip")
  }
  if starts_with(data, b"Rar!\x1A\x07\x00") {
    return Some("application/x-rar-compressed")
  }
  if starts_with(data, b"\x28\xB5\x2F\xFD") {
    return Some("application/zstd")
  }
  if starts_with(data, b"\x00asm") {
    return Some("application/wasm")
  }
  if starts_with(data, b"GGUF") {
    return Some("application/x-gguf")
  }
  if starts_with(data, b"PAR1") {
    return Some("application/vnd.apache.parquet")
  }
  None
}

///|
/// Match WHATWG §7.1 unknown document signatures (HTML, XML, PDF, PostScript).
fn match_doc(data : BytesView) -> String? {
  if starts_with(data, b"%PDF-") {
    return Some("application/pdf")
  }
  if starts_with(data, b"%!PS-Adobe-") {
    return Some("application/postscript")
  }
  // BOM checks
  if starts_with(data, b"\xFE\xFF") ||
    starts_with(data, b"\xFF\xFE") ||
    starts_with(data, b"\xEF\xBB\xBF") {
    return Some("text/plain")
  }
  let mut i = 0
  while i < data.length() && is_ws_byte(data[i].to_int()) {
    i = i + 1
  }
  if i >= data.length() {
    return None
  }
  if match_html_tag(data, i, b"<!doctype html") ||
    match_html_tag(data, i, b"<html") ||
    match_html_tag(data, i, b"<head") ||
    match_html_tag(data, i, b"<script") ||
    match_html_tag(data, i, b"<iframe") ||
    match_html_tag(data, i, b"<h1") ||
    match_html_tag(data, i, b"<div") ||
    match_html_tag(data, i, b"<font") ||
    match_html_tag(data, i, b"<table") ||
    match_html_tag(data, i, b"<a") ||
    match_html_tag(data, i, b"<style") ||
    match_html_tag(data, i, b"<title") ||
    match_html_tag(data, i, b"<b") ||
    match_html_tag(data, i, b"<body") ||
    match_html_tag(data, i, b"<br") ||
    match_html_tag(data, i, b"<p") ||
    match_html_tag(data, i, b"<!--") {
    return Some("text/html")
  }
  if data.length() - i >= 5 &&
    data[i] == b'<' &&
    data[i + 1] == b'?' &&
    data[i + 2] == b'x' &&
    data[i + 3] == b'm' &&
    data[i + 4] == b'l' {
    return Some("text/xml")
  }
  None
}
