///|
/// Clamp a multipart part count limit to `[1, 1024]`.
pub fn clamp_part_limit(
  n : Int32,
) -> Int32 where {
  proof_ensure: r => valid_part_limit(r),
} {
  if n < 1 {
    1
  } else if n > 1024 {
    1024
  } else {
    n
  }
}

///|
/// Compute the remaining multipart body bytes within `limit`.
pub fn remaining_body_bytes(
  used : Int32,
  limit : Int32,
) -> Int32 where {
  proof_require: used >= 0 && limit >= 0 && used <= limit,
  proof_ensure: r => r >= 0 && used + r == limit,
} {
  limit - used
}

///|
/// Verify that an RFC 2046 multipart boundary length is within `[1, 70]`.
pub fn valid_boundary_len(
  len : Int32,
) -> Bool where {
  proof_require: len >= 1 && len <= 70,
  proof_ensure: r => r,
} {
  len >= 1 && len <= 70
}
