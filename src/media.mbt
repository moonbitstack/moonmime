// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A media type: `text/plain; charset=utf-8`.
///
/// `essence` is the lowercased `type/subtype`; `params` keeps the parameters in
/// order, names lowercased and quoted values unquoted. A malformed parameter is
/// dropped rather than guessed at.
#derive(Eq, Debug)
pub(all) struct MediaType {
  essence : String
  params : Array[(String, String)]
}

///|
pub extend MediaType with Eq::{equal, not_equal}

///|
pub extend MediaType with Debug::{to_repr}

///|
/// Parse a header value into a media type. Lenient: anything that is not a
/// parameter is left out, so an empty or foreign value yields an empty essence
/// rather than an error.
pub fn media_type(s : StringView) -> MediaType {
  let semi = index_char(s, 0x3B, 0)
  let head = if semi < 0 { s } else { s[0:semi] }
  let params : Array[(String, String)] = if semi < 0 {
    []
  } else {
    parse_params(s[semi + 1:])
  }
  { essence: trim(head).to_lower(), params, }
}

///|
/// Parse a header value the way the MIME Sniffing standard reads one, and
/// refuse the rest: `None` when the value is not a `type/subtype` of tokens.
pub fn MediaType::parse(s : StringView) -> MediaType? {
  let text = trim(s)
  let n = text.length()
  let mut i = 0
  let type_start = i
  while i < n && text.at(i).to_int() != 0x2F {
    i += 1
  }
  let kind = text[type_start:i]
  guard i < n && is_token(kind) else { return None }
  i += 1
  let subtype_start = i
  while i < n && text.at(i).to_int() != 0x3B {
    i += 1
  }
  let subtype = trim_end(text[subtype_start:i])
  guard is_token(subtype) else { return None }
  let params : Array[(String, String)] = []
  while i < n {
    i += 1
    while i < n && is_space(text.at(i).to_int()) {
      i += 1
    }
    let name_start = i
    while i < n && text.at(i).to_int() != 0x3B && text.at(i).to_int() != 0x3D {
      i += 1
    }
    let name = text[name_start:i].to_lower().to_owned()
    if i < n {
      if text.at(i).to_int() == 0x3B {
        continue
      }
      i += 1
    }
    if i >= n {
      break
    }
    let value : String? = if text.at(i).to_int() == 0x22 {
      let (quoted, after) = collect_quoted(text, i)
      i = after
      while i < n && text.at(i).to_int() != 0x3B {
        i += 1
      }
      Some(quoted)
    } else {
      let value_start = i
      while i < n && text.at(i).to_int() != 0x3B {
        i += 1
      }
      let bare = trim_end(text[value_start:i])
      if bare.is_empty() {
        None
      } else {
        Some(bare.to_owned())
      }
    }
    match value {
      Some(v) =>
        if !name.is_empty() &&
          is_token(name[:]) &&
          is_quoted_string_token(v[:]) &&
          !has_name(params, name) {
          params.push((name, v))
        }
      None => ()
    }
  }
  let out = StringBuilder()
  out.write_string(kind.to_lower().to_owned())
  out.write_char('/')
  out.write_string(subtype.to_lower().to_owned())
  Some({ essence: out.to_string(), params, })
}

///|
/// The type half: `text` in `text/plain`.
pub fn MediaType::type_(self : MediaType) -> String {
  match index_char(self.essence[:], 0x2F, 0) {
    -1 => self.essence
    at => self.essence[0:at].to_owned()
  }
}

///|
/// The subtype half: `plain` in `text/plain`, empty when there is no slash.
pub fn MediaType::subtype(self : MediaType) -> String {
  match index_char(self.essence[:], 0x2F, 0) {
    -1 => ""
    at => self.essence[at + 1:].to_owned()
  }
}

///|
/// The RFC 6839 structured syntax suffix without `+`: `json` for
/// `application/problem+json`, `xml` for `image/svg+xml`, `None` otherwise.
pub fn MediaType::suffix(self : MediaType) -> String? {
  let sub = self.subtype()
  let mut plus = -1
  for i = 0; i < sub.length(); i = i + 1 {
    if sub.at(i).to_int() == 0x2B {
      plus = i
    }
  }
  if plus < 0 || plus == sub.length() - 1 {
    None
  } else {
    Some(sub[plus + 1:].to_owned())
  }
}

///|
/// The RFC 6838 registration tree prefix without `.`: `vnd` for
/// `application/vnd.api+json`, `prs` for `text/prs.lines.tag`, `x` for
/// `application/x.custom`, `None` for the standards tree.
pub fn MediaType::tree(self : MediaType) -> String? {
  let sub = self.subtype()
  let dot = index_char(sub[:], 0x2E, 0)
  if dot <= 0 {
    return None
  }
  let prefix = sub[0:dot].to_owned()
  if prefix == "vnd" || prefix == "prs" || prefix == "x" {
    Some(prefix)
  } else {
    None
  }
}

///|
/// A parameter by lowercased name, quoted or bare.
#alias("_[_]")
pub fn MediaType::param(self : MediaType, name : StringView) -> String? {
  let want = name.to_lower()
  for pair in self.params {
    if pair.0[:] == want {
      return Some(pair.1)
    }
  }
  None
}

///|
/// Back to a header value. A value that is not a token goes out quoted, which
/// keeps a boundary with spaces or quotes in one piece.
pub impl Show for MediaType with fn to_string(self) {
  let out = StringBuilder()
  out.write_string(self.essence)
  for pair in self.params {
    out.write_char(';')
    out.write_char(' ')
    out.write_string(pair.0)
    out.write_char('=')
    if is_token(pair.1[:]) {
      out.write_string(pair.1)
    } else {
      out.write_char('"')
      for i in 0..<pair.1.length() {
        let c = pair.1[i].to_int()
        if c == 0x22 || c == 0x5C {
          out.write_char('\\')
        }
        out.write_view(pair.1[i:i + 1])
      }
      out.write_char('"')
    }
  }
  out.to_string()
}

///|
pub extend MediaType with Show::{to_string, output}

///|
/// `name=value; ...` from the part of a header after its first `;`.
fn parse_params(s : StringView) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let n = s.length()
  let mut i = 0
  while i < n {
    while i < n && (is_space(s.at(i).to_int()) || s.at(i).to_int() == 0x3B) {
      i += 1
    }
    let name_start = i
    while i < n &&
          s.at(i).to_int() != 0x3D &&
          s.at(i).to_int() != 0x3B &&
          !is_space(s.at(i).to_int()) {
      i += 1
    }
    let mut name_end = i
    while name_end > name_start && is_space(s.at(name_end - 1).to_int()) {
      name_end -= 1
    }
    while i < n && is_space(s.at(i).to_int()) {
      i += 1
    }
    guard i < n && s.at(i).to_int() == 0x3D else {
      while i < n && s.at(i).to_int() != 0x3B {
        i += 1
      }
      continue
    }
    let name = s[name_start:name_end].to_owned()
    i += 1
    while i < n && is_space(s.at(i).to_int()) {
      i += 1
    }
    if i < n && s.at(i).to_int() == 0x22 {
      i += 1
      let value = StringBuilder()
      while i < n && s.at(i).to_int() != 0x22 {
        if s.at(i).to_int() == 0x5C && i + 1 < n {
          i += 1
        }
        value.write_view(s[i:i + 1])
        i += 1
      }
      if i < n {
        i += 1
      }
      out.push((name.to_lower(), value.to_string()))
    } else {
      let value_start = i
      while i < n && s.at(i).to_int() != 0x3B {
        i += 1
      }
      out.push((name.to_lower(), trim(s[value_start:i])))
    }
  }
  out
}
