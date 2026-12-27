// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn code(c : Char) -> Int32 {
  c.to_int()
}

///|
fn byte_code(b : Byte) -> Int32 {
  b.to_int()
}

///|
fn lower(s : StringView) -> String {
  s.to_owned().to_lower()
}

///|
/// The character for one hex digit, upper-cased as RFC 2047's examples write it.
fn hex_digit(n : Int32) -> Char {
  if n < 10 {
    (code('0') + n).unsafe_to_char()
  } else {
    (code('A') + n - 10).unsafe_to_char()
  }
}

///|
/// WSP, the two characters RFC 5322 §2.2.2 allows as folding whitespace.
fn is_wsp(c : Char) -> Bool {
  c == ' ' || c == '\t'
}

///|
fn is_alpha(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// Whether every character is printable US-ASCII, which decides between writing
/// a header value as it stands and writing it as encoded words.
fn is_ascii_printable(s : StringView) -> Bool {
  s.all(c => code(c) >= 32 && code(c) <= 126)
}

///|
/// Whether a value can stand bare in a parameter.
fn is_token(s : StringView) -> Bool {
  if s.is_empty() {
    return false
  }
  for i in 0..<s.length() {
    if !is_tchar(s.at(i).to_int()) {
      return false
    }
  }
  true
}

///|
/// An RFC 7230 / RFC 9110 token character.
fn is_tchar(c : Int32) -> Bool {
  match c {
    '!'
    | '#'
    | '$'
    | '%'
    | '&'
    | '\''
    | '*'
    | '+'
    | '-'
    | '.'
    | '^'
    | '_'
    | '`'
    | '|'
    | '~'
    | '0'..<='9'
    | 'A'..<='Z'
    | 'a'..<='z' => true
    _ => false
  }
}

///|
fn trim(s : StringView) -> String {
  let mut from = 0
  let mut to = s.length()
  while from < to && is_space(s.at(from).to_int()) {
    from += 1
  }
  while to > from && is_space(s.at(to - 1).to_int()) {
    to -= 1
  }
  s[from:to].to_owned()
}

///|
fn trim_end(s : StringView) -> StringView {
  let mut to = s.length()
  while to > 0 && is_space(s.at(to - 1).to_int()) {
    to -= 1
  }
  s[0:to]
}

///|
/// A quoted string, read from the opening quote at `from`, with its escapes
/// resolved and the quotes gone. Also answers where reading stopped.
fn collect_quoted(s : StringView, from : Int32) -> (String, Int32) {
  let n = s.length()
  let out = StringBuilder()
  let mut i = from + 1
  while i < n {
    let c = s.at(i).to_int()
    if c == 0x22 {
      return (out.to_string(), i + 1)
    }
    if c == 0x5C {
      if i + 1 >= n {
        out.write_char('\\')
        return (out.to_string(), n)
      }
      out.write_view(s[i + 1:i + 2])
      i += 2
      continue
    }
    out.write_view(s[i:i + 1])
    i += 1
  }
  (out.to_string(), n)
}

///|
fn has_name(params : Array[(String, String)], name : String) -> Bool {
  for pair in params {
    if pair.0 == name {
      return true
    }
  }
  false
}

///|
/// The characters a quoted-string may carry: TAB, printable ASCII, and the
/// upper half of Latin-1.
fn is_quoted_string_token(s : StringView) -> Bool {
  for i in 0..<s.length() {
    let c = s.at(i).to_int()
    if c != 0x09 && !(c >= 0x20 && c <= 0x7E) && !(c >= 0x80 && c <= 0xFF) {
      return false
    }
  }
  true
}

///|
fn is_space(c : Int32) -> Bool {
  c == 0x20 || c == 0x09 || c == 0x0D || c == 0x0A
}

///|
fn index_char(s : StringView, needle : Int32, from : Int32) -> Int32 {
  for i = from; i < s.length(); i = i + 1 {
    if s.at(i).to_int() == needle {
      return i
    }
  }
  -1
}
