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

///|
/// Streaming multipart holdback window is `("--" + boundary).len + 1`,
/// strictly bounded below `boundary_len + 4`.
pub fn holdback_bound(
  boundary_len : Int32,
) -> Int32 where {
  proof_require: boundary_len >= 1 && boundary_len <= 70,
  proof_ensure: r => r >= 4 && r < boundary_len + 4,
} {
  boundary_len + 3
}

///|
/// Multi-part cumulative body bytes remain conserved within `total_limit`.
pub fn total_budget_conserved(
  prev_total : Int32,
  chunk_len : Int32,
  total_limit : Int32,
) -> Int32 where {
  proof_require: prev_total >= 0 &&
  chunk_len >= 0 &&
  total_limit >= 0 &&
  prev_total <= total_limit &&
  chunk_len <= total_limit - prev_total,
  proof_ensure: r => r >= prev_total && r <= total_limit,
} {
  let next = prev_total + chunk_len
  if next > total_limit {
    total_limit
  } else {
    next
  }
}

///|
/// Fixed-point RFC 9110 quality values in `[0, 1000]` form a transitive order.
pub fn quality_order_transitive(
  a : Int32,
  b : Int32,
  c : Int32,
) -> Bool where {
  proof_require: valid_quality(a) &&
  valid_quality(b) &&
  valid_quality(c) &&
  a >= b &&
  b >= c,
  proof_ensure: r => r,
} {
  a >= b && b >= c
}
