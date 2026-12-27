// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn collect_push(
  raw : BytesView,
  boundary : StringView,
  step : Int32,
  limits~ : @moonmime.Limits = @moonmime.limits,
  strict~ : Bool = false,
) -> Array[@moonmime.Part] raise @moonmime.Refused {
  let dec = @moonmime.MultipartDecoder::new(boundary, limits~, strict~)
  let parts : Array[@moonmime.Part] = []
  let mut cur_head : @moonmime.PartHead? = None
  let mut cur_body : Array[Byte] = []
  let handle = fn(events : Array[@moonmime.MultipartEvent]) {
    for ev in events {
      match ev {
        @moonmime.PartBegin(head) => {
          cur_head = Some(head)
          cur_body = []
        }
        @moonmime.PartData(chunk) =>
          for i = 0; i < chunk.length(); i = i + 1 {
            cur_body.push(chunk[i])
          }
        @moonmime.PartEnd =>
          match cur_head {
            Some(head) => {
              parts.push({
                headers: head.headers,
                body: Bytes::from_array(cur_body),
              })
              cur_head = None
            }
            None => ()
          }
        @moonmime.Done => ()
      }
    }
  }
  let mut i = 0
  while i < raw.length() {
    let end = if i + step > raw.length() { raw.length() } else { i + step }
    handle(dec.feed(raw[i:end]))
    i = end
  }
  handle(dec.finish())
  parts
}

///|
test "push decoder agrees with one-shot across chunk sizes" {
  let sample = "preamble\r\n" +
    "--b\r\nContent-Type: text/plain\r\n\r\nhola\r\n" +
    "--b\r\nContent-Type: text/html\r\n\r\n--b-fake\r\n--b--almost\r\n" +
    "--b\r\n\r\n\r\n" +
    "--b--\r\nepilogue"
  let raw = text_of(sample)
  let want = @moonmime.multipart(raw[:], "b")
  for step in [1, 2, 3, 5, 7, 13, 64] {
    let got = collect_push(raw[:], "b", step)
    assert_eq(got, want)
  }
}

///|
test "push decoder enforces total_size, header_bytes, and headers_per_part" {
  let raw = text_of(
    "--b\r\nX-A: 1\r\nX-B: 2\r\n\r\n123456\r\n--b\r\nX-C: 3\r\n\r\n789012\r\n--b--\r\n",
  )
  let total_err = try {
    let _ = collect_push(
      raw[:],
      "b",
      3,
      limits=@moonmime.Limits::new(total_size=8),
    )
    false
  } catch {
    e => e.is_exceeded() && e.http_status() == 413
  }
  assert_true(total_err)

  let hdr_bytes_err = try {
    let _ = collect_push(
      raw[:],
      "b",
      2,
      limits=@moonmime.Limits::new(header_bytes=8),
    )
    false
  } catch {
    @moonmime.HeaderBytes(limit=8, ..) => true
    _ => false
  }
  assert_true(hdr_bytes_err)

  let hdr_cnt_err = try {
    let _ = collect_push(
      raw[:],
      "b",
      4,
      limits=@moonmime.Limits::new(headers_per_part=1),
    )
    false
  } catch {
    @moonmime.Headers(limit=1) => true
    _ => false
  }
  assert_true(hdr_cnt_err)
}
