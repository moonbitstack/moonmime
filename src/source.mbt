// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A body arriving in pieces: the next octets, and `None` once there are none.
///
/// The chunk is the source's to size — a socket read, a slice of a file, a
/// window of a buffer. A reader asks for one only when it needs the octets in
/// it, which is what lets a bound stop a body where it is crossed instead of
/// after the whole of it has been read.
pub(open) trait Source {
  fn next(Self) -> Bytes?
}

///|
/// A body held whole, handed over as one chunk.
struct Chunks {
  body : Bytes
  mut given : Bool
}

///|
/// The body `body` holds, as a source that hands it over once.
pub fn Chunks::new(body : BytesView) -> Chunks {
  { body: body.to_owned(), given: false, }
}

///|
pub extend Chunks with Source::{next}

///|
pub impl Source for Chunks with fn next(self) {
  if self.given {
    None
  } else {
    self.given = true
    Some(self.body)
  }
}

///|
/// The octets pulled and not yet consumed.
///
/// What is consumed is dropped, so the window holds one chunk plus the octets a
/// delimiter needs to be recognised across two chunks — never the body.
priv struct Feed {
  source : &Source
  mut buf : Array[Byte]
  mut start : Int32
  mut consumed : Int32
  mut ended : Bool
}

///|
fn Feed::new(source : &Source) -> Feed {
  { source, buf: [], start: 0, consumed: 0, ended: false, }
}

///|
fn Feed::length(self : Feed) -> Int32 {
  self.buf.length() - self.start
}

///|
fn Feed::pull(self : Feed) -> Bool {
  while !self.ended {
    match self.source.next() {
      Some(chunk) =>
        if chunk.length() > 0 {
          for i = 0; i < chunk.length(); i = i + 1 {
            self.buf.push(chunk[i])
          }
          return true
        }
      None => self.ended = true
    }
  }
  false
}

///|
fn Feed::fill(self : Feed, n : Int32) -> Bool {
  while self.length() < n {
    if !self.pull() {
      return false
    }
  }
  true
}

///|
fn Feed::drop(self : Feed, n : Int32) -> Unit {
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
fn Feed::take(self : Feed, n : Int32) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < n; i = i + 1 {
    out.push(self.buf[self.start + i])
  }
  Bytes::from_array(out)
}

///|
fn Feed::starts(self : Feed, needle : BytesView) -> Bool {
  if self.length() < needle.length() {
    return false
  }
  for j = 0; j < needle.length(); j = j + 1 {
    if self.buf[self.start + j] != needle[j] {
      return false
    }
  }
  true
}

///|
fn Feed::find(self : Feed, needle : BytesView, from : Int32) -> Int32? {
  let last = self.length() - needle.length()
  let mut i = from
  while i <= last {
    let mut same = true
    for j = 0; j < needle.length(); j = j + 1 {
      if self.buf[self.start + i + j] != needle[j] {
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
