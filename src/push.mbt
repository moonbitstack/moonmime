// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Events emitted by the push-mode non-blocking `MultipartDecoder`.
#derive(Eq, Debug)
pub(all) enum MultipartEvent {
  /// A new part's parsed header block has arrived.
  PartBegin(PartHead)
  /// A slice of the current part's body octets.
  PartData(Bytes)
  /// The current part's body has finished.
  PartEnd
  /// The closing boundary was consumed; no further parts will be emitted.
  Done
}

///|
pub extend MultipartEvent with Eq::{equal, not_equal}

///|
pub extend MultipartEvent with Debug::{to_repr}

///|
#derive(Eq)
priv enum PushPhase {
  Preamble
  AfterDelim
  Head
  Body
  Done
}

///|
/// Pure push-mode Sans-I/O multipart decoder: feed arbitrary byte slices (even
/// 1 byte at a time) and receive `MultipartEvent`s without blocking or I/O.
///
/// Enforces all five `Limits` bounds live during `feed()` and holds back at
/// most `boundary.length() + 3` bytes across chunk boundaries while scanning
/// for delimiters.
struct MultipartDecoder {
  needle : Bytes
  boundary : String
  limits : Limits
  strict : Bool
  mut buf : Array[Byte]
  mut start : Int32
  mut consumed : Int32
  mut head_at : Int32
  mut body_seen : Int32
  mut total_seen : Int32
  mut parts : Int32
  mut phase : PushPhase
}

///|
/// Create a push-mode decoder for `boundary`.
pub fn MultipartDecoder::new(
  boundary : StringView,
  limits~ : Limits = limits,
  strict~ : Bool = false,
) -> MultipartDecoder raise Refused {
  let boundary = boundary.to_owned()
  guard is_boundary(boundary[:]) else { raise Boundary(got=boundary) }
  {
    needle: ascii("--" + boundary),
    boundary,
    limits,
    strict,
    buf: [],
    start: 0,
    consumed: 0,
    head_at: 0,
    body_seen: 0,
    total_seen: 0,
    parts: 0,
    phase: PushPhase::Preamble,
  }
}

///|
/// The boundary this decoder splits on.
pub fn MultipartDecoder::boundary(self : MultipartDecoder) -> String {
  self.boundary
}

///|
fn MultipartDecoder::len(self : MultipartDecoder) -> Int32 {
  self.buf.length() - self.start
}

///|
fn MultipartDecoder::drop(self : MultipartDecoder, n : Int32) -> Unit {
  self.start = self.start + n
  self.consumed = self.consumed + n
  if self.start > 4096 && self.start * 2 > self.buf.length() {
    let rest : Array[Byte] = []
    for i = self.start; i < self.buf.length(); i = i + 1 {
      rest.push(self.buf[i])
    }
    self.buf = rest
    self.start = 0
  }
}

///|
fn MultipartDecoder::take(self : MultipartDecoder, n : Int32) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < n; i = i + 1 {
    out.push(self.buf[self.start + i])
  }
  Bytes::from_array(out)
}

///|
fn MultipartDecoder::starts(self : MultipartDecoder, pat : BytesView) -> Bool {
  if self.len() < pat.length() {
    return false
  }
  for j = 0; j < pat.length(); j = j + 1 {
    if self.buf[self.start + j] != pat[j] {
      return false
    }
  }
  true
}

///|
fn MultipartDecoder::find(self : MultipartDecoder, pat : BytesView) -> Int32? {
  let last = self.len() - pat.length()
  let mut i = 0
  while i <= last {
    let mut same = true
    for j = 0; j < pat.length(); j = j + 1 {
      if self.buf[self.start + i + j] != pat[j] {
        same = false
        break
      }
    }
    if same {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
fn MultipartDecoder::count(
  self : MultipartDecoder,
  n : Int32,
) -> Unit raise Refused {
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
/// Feed an arbitrary slice of octets and return all events ready so far.
pub fn MultipartDecoder::feed(
  self : MultipartDecoder,
  chunk : BytesView,
) -> Array[MultipartEvent] raise Refused {
  for i = 0; i < chunk.length(); i = i + 1 {
    self.buf.push(chunk[i])
  }
  let events : Array[MultipartEvent] = []
  let needle = self.needle[:]
  let n = needle.length()
  let mut progressing = true
  while progressing {
    match self.phase {
      PushPhase::Done => progressing = false
      PushPhase::Preamble =>
        match self.find(needle) {
          Some(at) => {
            self.drop(at + n)
            self.phase = PushPhase::AfterDelim
          }
          None => {
            let keep = n - 1
            if self.len() > keep {
              self.drop(self.len() - keep)
            }
            progressing = false
          }
        }
      PushPhase::AfterDelim => {
        if self.len() < 2 {
          progressing = false
          continue
        }
        if self.starts(b"--"[:]) {
          self.drop(2)
          self.phase = PushPhase::Done
          events.push(MultipartEvent::Done)
          progressing = false
          continue
        }
        if self.starts(b"\r\n"[:]) {
          self.drop(2)
        }
        self.head_at = self.consumed
        self.phase = PushPhase::Head
      }
      PushPhase::Head => {
        if self.len() < 2 {
          progressing = false
          continue
        }
        let headers : Array[(String, String)] = if self.starts(b"\r\n"[:]) {
          self.drop(2)
          []
        } else {
          match self.find(b"\r\n\r\n"[:]) {
            Some(at) => {
              let split = match self.find(needle) {
                Some(delim) => delim < at
                None => false
              }
              if split {
                if self.strict {
                  raise Malformed(at=self.head_at)
                }
                self.phase = PushPhase::Done
                events.push(MultipartEvent::Done)
                progressing = false
                continue
              }
              if at > self.limits.header_bytes {
                raise HeaderBytes(limit=self.limits.header_bytes, got=at)
              }
              let block = self.take(at)
              self.drop(at + 4)
              part_headers(block[:], max_headers=self.limits.headers_per_part)
            }
            None => {
              if self.len() > self.limits.header_bytes {
                raise HeaderBytes(
                  limit=self.limits.header_bytes,
                  got=self.len(),
                )
              }
              progressing = false
              continue
            }
          }
        }
        if self.parts == self.limits.parts {
          raise Parts(limit=self.limits.parts)
        }
        self.parts = self.parts + 1
        self.body_seen = 0
        self.phase = PushPhase::Body
        events.push(MultipartEvent::PartBegin({ headers, }))
      }
      PushPhase::Body =>
        match self.find(needle) {
          Some(at) => {
            let crlf = if at >= 2 { 2 } else { 0 }
            let length = at - crlf
            self.count(length)
            if length > 0 {
              events.push(MultipartEvent::PartData(self.take(length)))
              self.drop(length + crlf)
            } else {
              self.drop(at)
            }
            events.push(MultipartEvent::PartEnd)
            self.drop(n)
            self.phase = PushPhase::AfterDelim
          }
          None => {
            let length = self.len() - (n + 1)
            if length > 0 {
              self.count(length)
              events.push(MultipartEvent::PartData(self.take(length)))
              self.drop(length)
            }
            progressing = false
          }
        }
    }
  }
  events
}

///|
/// Signal end-of-input. In `strict` mode, raises `Malformed` if a part or
/// header block was left truncated without a closing delimiter.
pub fn MultipartDecoder::finish(
  self : MultipartDecoder,
) -> Array[MultipartEvent] raise Refused {
  let events : Array[MultipartEvent] = []
  match self.phase {
    PushPhase::Done => ()
    PushPhase::Preamble => {
      self.phase = PushPhase::Done
      events.push(MultipartEvent::Done)
    }
    PushPhase::AfterDelim | PushPhase::Head | PushPhase::Body => {
      if self.strict {
        raise Malformed(at=self.head_at)
      }
      if self.phase == PushPhase::Body {
        events.push(MultipartEvent::PartEnd)
      }
      self.phase = PushPhase::Done
      events.push(MultipartEvent::Done)
    }
  }
  events
}
