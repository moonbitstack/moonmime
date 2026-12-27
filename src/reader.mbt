// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The head of a part: its header fields, handed over before its body.
#derive(Eq, Debug)
pub(all) struct PartHead {
  headers : Array[(String, String)]
}

///|
pub extend PartHead with Eq::{equal, not_equal}

///|
pub extend PartHead with Debug::{to_repr}

///|
/// One of the part's own headers, by lowercased name.
#alias("_[_]")
pub fn PartHead::header(self : PartHead, name : StringView) -> String? {
  header_of(self.headers, name)
}

///|
/// The part's `Content-Type`, parsed; `None` when it has none.
pub fn PartHead::content_type(self : PartHead) -> MediaType? {
  match self.header("content-type") {
    Some(value) => Some(media_type(value[:]))
    None => None
  }
}

///|
/// The part's `Content-Disposition`, parsed; `None` when it has none.
pub fn PartHead::disposition(self : PartHead) -> Disposition? {
  match self.header("content-disposition") {
    Some(value) => Some(Disposition::parse(value[:]))
    None => None
  }
}

///|
/// The part's `Content-ID` without its angle brackets; `None` when it has none.
pub fn PartHead::content_id(self : PartHead) -> String? {
  match self.header("content-id") {
    Some(value) => Some(content_id_of(value[:]))
    None => None
  }
}

///|
/// Where a streaming multipart reader stands.
#derive(Eq)
priv enum Phase {
  Preamble
  Head
  Body
  Done
}

///|
/// Pull-mode streaming multipart reader: yields a part's head first, then its
/// body one chunk at a time, enforcing all five `Limits` bounds as octets
/// arrive.
struct PartsReader {
  feed : Feed
  needle : Bytes
  boundary : String
  limits : Limits
  strict : Bool
  mut phase : Phase
  mut head_at : Int32
  mut body_seen : Int32
  mut total_seen : Int32
  mut parts : Int32
}

///|
/// Read `boundary`-delimited parts from `source`.
pub fn PartsReader::new(
  source : &Source,
  boundary : StringView,
  limits~ : Limits = limits,
  strict~ : Bool = false,
) -> PartsReader raise Refused {
  let boundary = boundary.to_owned()
  guard is_boundary(boundary[:]) else { raise Boundary(got=boundary) }
  {
    feed: Feed::new(source),
    needle: ascii("--" + boundary),
    boundary,
    limits,
    strict,
    phase: Phase::Preamble,
    head_at: 0,
    body_seen: 0,
    total_seen: 0,
    parts: 0,
  }
}

///|
/// Read parts out of a body that is already in hand.
pub fn PartsReader::over(
  body : BytesView,
  boundary : StringView,
  limits~ : Limits = limits,
  strict~ : Bool = false,
) -> PartsReader raise Refused {
  PartsReader::new(Chunks::new(body), boundary, limits~, strict~)
}

///|
/// The boundary the parts are delimited by.
pub fn PartsReader::boundary(self : PartsReader) -> String {
  self.boundary
}

///|
/// The next part's head, or `None` once the body has ended.
pub fn PartsReader::next_part(self : PartsReader) -> PartHead? raise Refused {
  if self.phase == Phase::Body {
    let mut more = self.read() is Some(_)
    while more {
      more = self.read() is Some(_)
    }
  }
  if self.phase == Phase::Done {
    return None
  }
  if self.phase == Phase::Preamble {
    if !self.skip_to_delimiter() {
      self.phase = Phase::Done
      return None
    }
    self.after_delimiter()
    if self.phase == Phase::Done {
      return None
    }
  }
  let headers = match self.read_head() {
    Some(headers) => headers
    None => return None
  }
  if self.parts == self.limits.parts {
    raise Parts(limit=self.limits.parts)
  }
  self.parts = self.parts + 1
  self.body_seen = 0
  self.phase = Phase::Body
  Some({ headers, })
}

///|
/// The next octets of the current part's body, or `None` at its end.
pub fn PartsReader::read(self : PartsReader) -> Bytes? raise Refused {
  if self.phase != Phase::Body {
    return None
  }
  let needle = self.needle[:]
  let n = needle.length()
  let mut answer : Bytes? = None
  let mut reading = true
  while reading {
    match self.feed.find(needle, 0) {
      Some(at) => {
        let crlf = if at >= 2 { 2 } else { 0 }
        let length = at - crlf
        self.count(length)
        reading = false
        if length == 0 {
          self.feed.drop(at)
          self.after_delimiter()
        } else {
          let chunk = self.feed.take(length)
          self.feed.drop(length + crlf)
          self.after_delimiter()
          answer = Some(chunk)
        }
      }
      None => {
        let length = self.feed.length() - (n + 1)
        if length > 0 {
          self.count(length)
          let chunk = self.feed.take(length)
          self.feed.drop(length)
          answer = Some(chunk)
          reading = false
        } else if !self.feed.pull() {
          if self.strict {
            raise Malformed(at=self.head_at)
          }
          self.phase = Phase::Done
          reading = false
        }
      }
    }
  }
  answer
}

///|
fn PartsReader::count(self : PartsReader, n : Int32) -> Unit raise Refused {
  if self.body_seen + n > self.limits.part_size {
    raise Part(limit=self.limits.part_size, got=self.body_seen + n)
  }
  if self.total_seen + n > self.limits.total_size {
    raise Total(limit=self.limits.total_size, got=self.total_seen + n)
  }
  self.body_seen = self.body_seen + n
  self.total_seen = self.total_seen + n
}

///|
fn PartsReader::skip_to_delimiter(self : PartsReader) -> Bool {
  let n = self.needle.length()
  let mut found = false
  let mut searching = true
  while searching {
    match self.feed.find(self.needle[:], 0) {
      Some(at) => {
        self.feed.drop(at)
        found = true
        searching = false
      }
      None => {
        let length = self.feed.length()
        if length > n - 1 {
          self.feed.drop(length - (n - 1))
        }
        if !self.feed.pull() {
          searching = false
        }
      }
    }
  }
  found
}

///|
fn PartsReader::after_delimiter(self : PartsReader) -> Unit {
  self.feed.drop(self.needle.length())
  self.feed.fill(2) |> ignore
  if self.feed.starts(b"--"[:]) {
    self.feed.drop(2)
    self.phase = Phase::Done
    return
  }
  if self.feed.starts(b"\r\n"[:]) {
    self.feed.drop(2)
  }
  self.head_at = self.feed.consumed
  self.phase = Phase::Head
}

///|
fn PartsReader::read_head(
  self : PartsReader,
) -> Array[(String, String)]? raise Refused {
  self.feed.fill(2) |> ignore
  if self.feed.starts(b"\r\n"[:]) {
    self.feed.drop(2)
    return Some([])
  }
  match self.collect_head() {
    Some(block) =>
      Some(part_headers(block[:], max_headers=self.limits.headers_per_part))
    None => None
  }
}

///|
fn PartsReader::collect_head(self : PartsReader) -> Bytes? raise Refused {
  let mut block : Bytes? = None
  let mut searching = true
  while searching {
    match self.feed.find(b"\r\n\r\n"[:], 0) {
      Some(at) => {
        searching = false
        let split = match self.feed.find(self.needle[:], 0) {
          Some(delimiter) => delimiter < at
          None => false
        }
        if split {
          block = self.broken()
        } else {
          if at > self.limits.header_bytes {
            raise HeaderBytes(limit=self.limits.header_bytes, got=at)
          }
          block = Some(self.feed.take(at))
          self.feed.drop(at + 4)
        }
      }
      None => {
        let head = self.feed.consumed - self.head_at + self.feed.length()
        if head > self.limits.header_bytes {
          raise HeaderBytes(limit=self.limits.header_bytes, got=head)
        }
        if !self.feed.pull() {
          searching = false
          block = self.broken()
        }
      }
    }
  }
  block
}

///|
fn PartsReader::broken(self : PartsReader) -> Bytes? raise Refused {
  if self.strict {
    raise Malformed(at=self.head_at)
  }
  self.phase = Phase::Done
  None
}
