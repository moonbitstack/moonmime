// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Whether `data` contains any WHATWG binary data byte (§3):
/// `0x00..=0x08`, `0x0B`, `0x0E..=0x1A`, or `0x1C..=0x1F`.
pub fn is_binary_data(data : BytesView) -> Bool {
  let limit = if data.length() > 512 { 512 } else { data.length() }
  for i = 0; i < limit; i = i + 1 {
    let b = data[i].to_int()
    if b <= 0x08 ||
      b == 0x0B ||
      (b >= 0x0E && b <= 0x1A) ||
      (b >= 0x1C && b <= 0x1F) {
      return true
    }
  }
  false
}

///|
/// Sniff the MIME type essence of `data` according to the WHATWG MIME Sniffing
/// Living Standard (`mimesniff`).
///
/// - When `no_sniff` is `true` (corresponding to `X-Content-Type-Options:
///   nosniff`), the normalized `supplied` essence is returned verbatim and
///   never elevated (for example, `text/plain` is never upgraded to
///   `text/html`). If `supplied` is absent or empty, `application/octet-stream`
///   is returned.
/// - Only the first 1445 bytes are inspected.
pub fn sniff(
  data : BytesView,
  supplied? : StringView,
  no_sniff~ : Bool = false,
) -> String {
  let head_len = if data.length() > 1445 { 1445 } else { data.length() }
  let head = data[0:head_len]
  let sup = match supplied {
    Some(s) => norm_essence(s)
    None => ""
  }
  if no_sniff {
    return if sup.is_empty() { "application/octet-stream" } else { sup }
  }
  // §7.2: missing, unknown, or octet-stream supplied type triggers full sniff.
  if sup.is_empty() ||
    sup == "unknown/unknown" ||
    sup == "*/*" ||
    sup == "application/unknown" ||
    sup == "application/octet-stream" {
    return sniff_unknown(head)
  }
  // Preserve explicit XML types without downgrading.
  if sup == "text/xml" || sup == "application/xml" || has_suffix(sup, "+xml") {
    return sup
  }
  // §7.3: text/plain binary-vs-text check; never elevate text/plain to HTML.
  if sup == "text/plain" {
    if is_binary_data(head) {
      return "application/octet-stream"
    }
    return "text/plain"
  }
  if sup.has_prefix("image/") {
    match match_image(head) {
      Some(m) => return m
      None => return sup
    }
  }
  if sup.has_prefix("audio/") || sup.has_prefix("video/") {
    match match_audio_video(head) {
      Some(m) => return m
      None => return sup
    }
  }
  sup
}

///|
/// Sniff when no reliable `supplied` MIME type is available.
fn sniff_unknown(head : BytesView) -> String {
  match match_doc(head) {
    Some(m) => return m
    None => ()
  }
  match match_image(head) {
    Some(m) => return m
    None => ()
  }
  match match_audio_video(head) {
    Some(m) => return m
    None => ()
  }
  match match_font(head) {
    Some(m) => return m
    None => ()
  }
  match match_archive_or_data(head) {
    Some(m) => return m
    None => ()
  }
  if !is_binary_data(head) {
    "text/plain"
  } else {
    "application/octet-stream"
  }
}

///|
fn norm_essence(raw : StringView) -> String {
  let s = raw.to_owned().to_lower()
  let mut semi = s.length()
  for i = 0; i < s.length(); i = i + 1 {
    if s[i].to_int() == 0x3B {
      semi = i
      break
    }
  }
  s[0:semi].trim().to_owned()
}

///|
fn has_suffix(s : String, suffix : String) -> Bool {
  if s.length() < suffix.length() {
    return false
  }
  let start = s.length() - suffix.length()
  s[start:].to_owned() == suffix
}
