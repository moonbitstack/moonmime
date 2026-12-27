// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One parsed media range from an HTTP `Accept` header (RFC 9110 §12.5.1).
///
/// `q` is stored in fixed-point milli-units `[0, 1000]` so quality comparisons
/// are exact and free of floating-point rounding drift.
#derive(Eq, Debug)
pub(all) struct AcceptItem {
  range : MediaType
  q : Int32
}

///|
pub extend AcceptItem with Eq::{equal, not_equal}

///|
pub extend AcceptItem with Debug::{to_repr}

///|
/// Parse an RFC 9110 §12.4.2 quality value (`0`, `1`, `0.000`..`1.000`) into
/// fixed-point milli-units `[0, 1000]`.
fn parse_q(raw : StringView) -> Int32? {
  let s = trim(raw)
  let n = s.length()
  if n == 0 {
    return None
  }
  let first = s.at(0).to_int()
  if first != 0x30 && first != 0x31 {
    return None
  }
  let whole = (first - 0x30) * 1000
  if n == 1 {
    return Some(whole)
  }
  if s.at(1).to_int() != 0x2E {
    return None
  }
  let frac_len = n - 2
  if frac_len == 0 || frac_len > 3 {
    return None
  }
  let mut frac = 0
  let mut scale = 100
  for i = 2; i < n; i = i + 1 {
    let c = s.at(i).to_int()
    if c < 0x30 || c > 0x39 {
      return None
    }
    frac = frac + (c - 0x30) * scale
    scale = scale / 10
  }
  if whole == 1000 && frac > 0 {
    return None
  }
  Some(whole + frac)
}

///|
/// Compute the media-range specificity score of an `AcceptItem`.
fn range_specificity(mt : MediaType) -> Int32 {
  let t = mt.type_()
  let s = mt.subtype()
  let mut score = 0
  if t != "*" {
    score = score + 2
  }
  if s != "*" {
    score = score + 2
  }
  score + mt.params.length()
}

///|
/// Parse an HTTP `Accept` header (RFC 9110 §12.5.1) into media ranges sorted
/// by descending quality `q`, then descending specificity.
pub fn parse_accept(header : StringView) -> Array[AcceptItem] {
  let items : Array[AcceptItem] = []
  let n = header.length()
  let mut start = 0
  let mut in_quotes = false
  let mut escaped = false
  for i = 0; i <= n; i = i + 1 {
    let at_end = i == n
    let c = if at_end { 0x2C } else { header.at(i).to_int() }
    if !at_end && in_quotes {
      if escaped {
        escaped = false
      } else if c == 0x5C {
        escaped = true
      } else if c == 0x22 {
        in_quotes = false
      }
      continue
    }
    if !at_end && c == 0x22 {
      in_quotes = true
      continue
    }
    if at_end || c == 0x2C {
      let part = trim(header[start:i])
      start = i + 1
      if part.is_empty() {
        continue
      }
      match MediaType::parse(part[:]) {
        Some(mt) => {
          let mut q = 1000
          let mut valid_q = true
          let media_params : Array[(String, String)] = []
          for pair in mt.params {
            if pair.0 == "q" {
              match parse_q(pair.1[:]) {
                Some(v) => q = v
                None => valid_q = false
              }
            } else {
              media_params.push(pair)
            }
          }
          if valid_q {
            items.push({
              range: { essence: mt.essence, params: media_params, },
              q,
            })
          }
        }
        None => ()
      }
    }
  }
  // Stable insertion sort: q descending, specificity descending.
  for i = 1; i < items.length(); i = i + 1 {
    let cur = items[i]
    let cur_spec = range_specificity(cur.range)
    let mut j = i - 1
    while j >= 0 {
      let prev = items[j]
      let prev_spec = range_specificity(prev.range)
      let better = cur.q > prev.q || (cur.q == prev.q && cur_spec > prev_spec)
      if better {
        items[j + 1] = prev
        j = j - 1
      } else {
        break
      }
    }
    items[j + 1] = cur
  }
  items
}

///|
/// Whether `candidate` matches `range` and, if so, the match specificity.
fn match_range(candidate : MediaType, range : MediaType) -> Int32? {
  let rt = range.type_()
  let rs = range.subtype()
  if rt != "*" && rt != candidate.type_() {
    return None
  }
  if rs != "*" && rs != candidate.subtype() {
    return None
  }
  if rt == "*" && rs != "*" {
    return None
  }
  for pair in range.params {
    match candidate.param(pair.0[:]) {
      Some(val) => if val.to_lower() != pair.1.to_lower() { return None }
      None => return None
    }
  }
  Some(range_specificity(range))
}

///|
/// Select the best matching media type from `candidates` for an HTTP `Accept`
/// header (RFC 9110 §12.5.1).
///
/// Each candidate is matched against its single most specific media range in
/// `accept`; an explicit `q=0` rejects that candidate even if a broader
/// wildcard range accepts it. Ties preserve `candidates` order.
pub fn negotiate(
  accept : StringView,
  candidates : ArrayView[String],
) -> MediaType? {
  let ranges = parse_accept(accept)
  if ranges.length() == 0 || candidates.length() == 0 {
    return None
  }
  let mut best : MediaType? = None
  let mut best_q = 0
  let mut best_spec = -1
  for raw in candidates {
    let cand = match MediaType::parse(raw[:]) {
      Some(mt) => mt
      None => continue
    }
    let mut matched = false
    let mut cand_q = 0
    let mut cand_spec = -1
    for item in ranges {
      match match_range(cand, item.range) {
        Some(spec) =>
          if !matched ||
            spec > cand_spec ||
            (spec == cand_spec && item.q > cand_q) {
            matched = true
            cand_spec = spec
            cand_q = item.q
          }
        None => ()
      }
    }
    if matched && cand_q > 0 {
      if cand_q > best_q || (cand_q == best_q && cand_spec > best_spec) {
        best = Some(cand)
        best_q = cand_q
        best_spec = cand_spec
      }
    }
  }
  best
}
