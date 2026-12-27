// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A parsed `Content-Disposition` header (RFC 6266 / RFC 8187 / RFC 2231).
///
/// `kind` is the lowercased disposition type — `inline`, `attachment`,
/// `form-data` — and `params` the rest, names lowercased and quoted values
/// unquoted. RFC 2231 multi-segment continuations (`filename*0*=...;
/// filename*1*=...`) are automatically merged into `filename*` / `filename`.
#derive(Eq, Debug)
pub(all) struct Disposition {
  kind : String
  params : Array[(String, String)]
}

///|
pub extend Disposition with Eq::{equal, not_equal}

///|
pub extend Disposition with Debug::{to_repr}

///|
/// Parse a header value. Lenient, like `media_type`.
pub fn Disposition::parse(s : StringView) -> Disposition {
  let semi = index_char(s, 0x3B, 0)
  let head = if semi < 0 { s } else { s[0:semi] }
  let raw_params : Array[(String, String)] = if semi < 0 {
    []
  } else {
    parse_params(s[semi + 1:])
  }
  { kind: trim(head).to_lower(), params: merge_continuations(raw_params), }
}

///|
/// A parameter by lowercased name.
#alias("_[_]")
pub fn Disposition::param(self : Disposition, name : StringView) -> String? {
  let want = name.to_lower()
  for pair in self.params {
    if pair.0[:] == want {
      return Some(pair.1)
    }
  }
  None
}

///|
/// The filename the disposition names, `filename*` first (RFC 6266 §4.3).
///
/// A `filename*` that is not UTF-8 falls back to the plain `filename`.
pub fn Disposition::filename(self : Disposition) -> String? {
  match self.param("filename*") {
    Some(ext) =>
      match decode_ext(ext) {
        Some(name) => Some(name)
        None => self.param("filename")
      }
    None => self.param("filename")
  }
}

///|
/// The `Content-Disposition` value naming `filename` (RFC 6266 / RFC 8187).
///
/// A plain ASCII filename goes out quoted. Any filename containing non-ASCII
/// characters, quotes, backslashes, or control characters goes out with both an
/// ASCII-safe fallback `filename="..."` and `filename*=utf-8''...` so older
/// receivers stay safe from header injection while modern receivers decode the
/// exact Unicode name.
pub fn content_disposition(
  filename : StringView,
  inline~ : Bool = false,
) -> String {
  let kind = if inline { "inline" } else { "attachment" }
  kind + "; " + filename_param(filename)
}

///|
/// The `filename` parameter for `multipart/form-data` uploads (RFC 7578 / 5987).
///
/// Emits only `filename*=utf-8''...` when the name leaves plain ASCII so
/// receivers that prefer the first parameter (such as Python's `email`) decode
/// the exact Unicode filename instead of a lossy ASCII fallback.
fn form_filename_param(filename : StringView) -> String {
  if quoted_safe(filename) {
    "filename=\"" + filename.to_owned() + "\""
  } else {
    "filename*=utf-8''" + @percent.encode(filename)
  }
}

///|
/// The `filename` parameter, plain or dual plain + extended (RFC 6266 / 8187).
fn filename_param(filename : StringView) -> String {
  if quoted_safe(filename) {
    "filename=\"" + filename.to_owned() + "\""
  } else {
    "filename=\"" +
    ascii_fallback(filename) +
    "\"; filename*=utf-8''" +
    @percent.encode(filename)
  }
}

///|
/// Replace quotes, backslashes, control characters, and non-ASCII characters
/// with `_` to form a safe ASCII fallback `filename` parameter.
fn ascii_fallback(s : StringView) -> String {
  let out = StringBuilder()
  for i in 0..<s.length() {
    let c = s.at(i).to_int()
    if c >= 0x20 && c <= 0x7E && c != 0x22 && c != 0x5C {
      out.write_view(s[i:i + 1])
    } else {
      out.write_char('_')
    }
  }
  out.to_string()
}

///|
/// Merge RFC 2231 multi-segment parameter continuations (`name*0*`, `name*1*`,
/// or `name*0`, `name*1`) into a single parameter (`name*` or `name`).
fn merge_continuations(
  params : Array[(String, String)],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let groups : Array[(String, Bool, Array[(Int32, String)])] = []
  for pair in params {
    match split_continuation(pair.0) {
      Some((base, idx, encoded)) => {
        let mut found = false
        for g in groups {
          if g.0 == base {
            g.2.push((idx, pair.1))
            found = true
            break
          }
        }
        if !found {
          groups.push((base, encoded, [(idx, pair.1)]))
        }
      }
      None => out.push(pair)
    }
  }
  for g in groups {
    let (base, encoded, segs) = g
    segs.sort_by(fn(a, b) { a.0.compare(b.0) })
    let joined = StringBuilder()
    for seg in segs {
      joined.write_string(seg.1)
    }
    let key = if encoded { base + "*" } else { base }
    if !has_name(out, key) {
      out.push((key, joined.to_string()))
    }
  }
  out
}

///|
/// Split a parameter name like `filename*0*` into `("filename", 0, true)`.
fn split_continuation(name : String) -> (String, Int32, Bool)? {
  let star = index_char(name[:], 0x2A, 0)
  if star <= 0 || star == name.length() - 1 {
    return None
  }
  let n = name.length()
  let mut encoded = false
  let digits_end = if name.at(n - 1).to_int() == 0x2A {
    encoded = true
    n - 1
  } else {
    n
  }
  if digits_end <= star + 1 {
    return None
  }
  let mut idx = 0
  for i = star + 1; i < digits_end; i = i + 1 {
    let c = name.at(i).to_int()
    if c < 0x30 || c > 0x39 {
      return None
    }
    idx = idx * 10 + (c - 0x30)
  }
  Some((name[0:star].to_owned(), idx, encoded))
}

///|
/// The `charset'lang'value` of a `filename*`, decoded when the charset is UTF-8.
fn decode_ext(ext : String) -> String? {
  let first = index_char(ext[:], 0x27, 0)
  if first < 0 {
    return None
  }
  let rest = ext[first + 1:]
  let second = index_char(rest, 0x27, 0)
  if second < 0 {
    return None
  }
  let charset = ext[0:first]
  let value = rest[second + 1:]
  if charset.to_lower() != "utf-8" {
    return None
  }
  Some(@percent.decode_lossy(value))
}

///|
/// Whether a filename can stand inside a quoted `filename` as it is.
fn quoted_safe(s : StringView) -> Bool {
  for i in 0..<s.length() {
    let c = s.at(i).to_int()
    if c < 0x20 || c > 0x7E || c == 0x22 || c == 0x5C {
      return false
    }
  }
  true
}
