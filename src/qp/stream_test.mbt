// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "streaming qp decoder matches one-shot across chunk sizes" {
  let samples : Array[Bytes] = [
    b"hello=20world=09\r\nline=\r\ntwo", b"caf=C3=A9   \r\nend=3Dtrue", b"soft=   \r\nbreak\nnext",
    b"trailing=20",
  ]
  for sample in samples {
    let want = @qp.decode(sample[:])
    for step in [1, 2, 3, 4, 5, 7, 16, 64] {
      let dec = @qp.QpDecoder::new()
      let out = Buffer()
      let mut i = 0
      while i < sample.length() {
        let end = if i + step > sample.length() {
          sample.length()
        } else {
          i + step
        }
        out.write_bytesview(dec.push(sample[i:end])[:])
        i = end
      }
      out.write_bytesview(dec.finish()[:])
      assert_eq(out.to_bytes(), want)
    }
  }
}

///|
test "streaming qp encoder matches one-shot across chunk sizes" {
  let samples : Array[Bytes] = [
    b"hello world   \r\nnext line\t", b"a=b=c=d=e=f=g=h=i=j=k=l=m=n=o=p=q=r=s=t=u=v=w=x=y=z=0=1=2=3=4=5=6=7=8=9",
    b"line1\nline2\rline3\r\nline4  ",
  ]
  for sample in samples {
    let want = @qp.encode(sample[:])
    for step in [1, 2, 3, 5, 7, 11, 32] {
      let enc = @qp.QpEncoder::new()
      let out = Buffer()
      let mut i = 0
      while i < sample.length() {
        let end = if i + step > sample.length() {
          sample.length()
        } else {
          i + step
        }
        out.write_bytesview(enc.push(sample[i:end])[:])
        i = end
      }
      out.write_bytesview(enc.finish()[:])
      assert_eq(out.to_bytes(), want)
    }
  }
}
