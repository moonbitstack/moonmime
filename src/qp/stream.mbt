// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Streaming Quoted-Printable decoder (RFC 2045 §6.7).
///
/// Holds back only the minimal incomplete trailing sequence (`=`, `=X`,
/// `= WSP*`, trailing WSP, or trailing `\r`) so arbitrarily chunked inputs
/// produce byte-for-byte identical output to `decode()`.
struct QpDecoder {
  strict : Bool
  mut pending : Array[Byte]
  mut offset : Int32
}

///|
/// Create a streaming Quoted-Printable decoder.
pub fn QpDecoder::new(strict~ : Bool = false) -> QpDecoder {
  { strict, pending: [], offset: 0, }
}

///|
/// Feed a chunk of encoded octets and return decoded octets ready so far.
pub fn QpDecoder::push(
  self : QpDecoder,
  chunk : BytesView,
) -> Bytes raise Refused {
  for i = 0; i < chunk.length(); i = i + 1 {
    self.pending.push(chunk[i])
  }
  let buf = Bytes::from_array(self.pending)
  let cut = safe_decode_cut(buf[:])
  if cut == 0 {
    return b""
  }
  let head = buf[0:cut]
  let rest : Array[Byte] = []
  for i = cut; i < buf.length(); i = i + 1 {
    rest.push(buf[i])
  }
  self.pending = rest
  try decode(head, strict=self.strict) catch {
    Malformed(at~) => raise Malformed(at=self.offset + at)
  } noraise {
    out => {
      self.offset = self.offset + cut
      out
    }
  }
}

///|
/// Flush any remaining held-back bytes at end of stream.
pub fn QpDecoder::finish(self : QpDecoder) -> Bytes raise Refused {
  if self.pending.length() == 0 {
    return b""
  }
  let tail = Bytes::from_array(self.pending)
  self.pending = []
  try decode(tail[:], strict=self.strict) catch {
    Malformed(at~) => raise Malformed(at=self.offset + at)
  } noraise {
    out => {
      self.offset = self.offset + tail.length()
      out
    }
  }
}

///|
/// Find the largest prefix length that cannot change when more bytes arrive.
///
/// Any trailing sequence starting at `\r`, `=`, or WSP is held back because
/// the next chunk might supply `\n` (for `\r\n`), hex digits (for `=XY`), or
/// a line ending (for soft breaks and trailing WSP stripping).
fn safe_decode_cut(data : BytesView) -> Int32 {
  let n = data.length()
  if n == 0 {
    return 0
  }
  // Never split a trailing `\r` from a possible following `\n`.
  let mut cut = n
  if data.at(cut - 1) == b'\r' {
    cut = cut - 1
  }
  // Walk back over trailing WSP that could be stripped at EOL or part of `= WSP* EOL`.
  while cut > 0 && is_wsp_byte(data.at(cut - 1)) {
    cut = cut - 1
  }
  // Hold back an `=` that precedes our trailing WSP/CR region.
  if cut > 0 && data.at(cut - 1) == b'=' {
    cut = cut - 1
  } else if cut >= 2 && data.at(cut - 2) == b'=' {
    cut = cut - 2
  }
  // If we held back an `=` followed by hex/other, make sure we did not stop
  // right inside a valid `=XY`? No, holding back `cut - 2` is safe whenever
  // an `=` sits in the last 2 bytes of `cut`; wait: if `=` is strictly inside
  // `data[cut:]`, only check if a trailing `=` starts within 2 bytes of `n`.
  let check_from = if n > 2 { n - 2 } else { 0 }
  let mut i = check_from
  while i < cut {
    if data.at(i) == b'=' {
      cut = i
      break
    }
    i = i + 1
  }
  // Guard against splitting a `= WSP*` sequence whose `=` precedes the WSP run.
  let mut j = cut
  while j > 0 && is_wsp_byte(data.at(j - 1)) {
    j = j - 1
  }
  if j > 0 && data.at(j - 1) == b'=' {
    cut = j - 1
  }
  cut
}

///|
/// Streaming Quoted-Printable encoder (RFC 2045 §6.7).
///
/// Tracks column width, pending `\r`, and trailing WSP across chunk boundaries
/// so the output is byte-for-byte identical to `encode()`.
struct QpEncoder {
  mut col : Int32
  mut pending_cr : Bool
  mut pending_wsp : Array[Byte]
}

///|
/// Create a streaming Quoted-Printable encoder.
pub fn QpEncoder::new() -> QpEncoder {
  { col: 0, pending_cr: false, pending_wsp: [], }
}

///|
fn QpEncoder::emit_piece(
  self : QpEncoder,
  out : Buffer,
  b : Byte,
  raw : Bool,
) -> Unit {
  if raw {
    if self.col + 1 > 75 {
      out.write_string_utf8("=\r\n")
      self.col = 0
    }
    out.write_byte(b)
    self.col = self.col + 1
  } else {
    if self.col + 3 > 75 {
      out.write_string_utf8("=\r\n")
      self.col = 0
    }
    let upper = hex_digit(byte_code(b) / 16)
    let lower = hex_digit(byte_code(b) % 16)
    out.write_string_utf8("=" + upper.to_string() + lower.to_string())
    self.col = self.col + 3
  }
}

///|
fn QpEncoder::flush_wsp(self : QpEncoder, out : Buffer, raw : Bool) -> Unit {
  for i = 0; i < self.pending_wsp.length(); i = i + 1 {
    self.emit_piece(out, self.pending_wsp[i], raw)
  }
  self.pending_wsp = []
}

///|
/// Feed a chunk of raw octets and return encoded octets ready so far.
pub fn QpEncoder::push(self : QpEncoder, chunk : BytesView) -> Bytes {
  let out = Buffer()
  for i = 0; i < chunk.length(); i = i + 1 {
    let b = chunk.at(i)
    if self.pending_cr {
      self.pending_cr = false
      if b == b'\n' {
        continue
      }
    }
    if b == b'\r' || b == b'\n' {
      self.flush_wsp(out, false)
      out.write_string_utf8("\r\n")
      self.col = 0
      if b == b'\r' {
        self.pending_cr = true
      }
      continue
    }
    if is_wsp_byte(b) {
      self.pending_wsp.push(b)
      continue
    }
    self.flush_wsp(out, true)
    self.emit_piece(out, b, qp_safe(b))
  }
  out.to_bytes()
}

///|
/// Flush any trailing whitespace held back at end of stream (encoded as
/// `=20`/`=09` per RFC 2045 §6.7).
pub fn QpEncoder::finish(self : QpEncoder) -> Bytes {
  let out = Buffer()
  self.pending_cr = false
  self.flush_wsp(out, false)
  out.to_bytes()
}
