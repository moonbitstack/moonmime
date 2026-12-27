// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// What a multipart body is allowed to be.
///
/// Every bound is checked while octets arrive rather than after buffering the
/// whole body: part count, single-part size, total body size, header block
/// size, and header field count per part.
#derive(Eq, Debug)
pub(all) struct Limits {
  parts : Int32
  part_size : Int32
  total_size : Int32
  header_bytes : Int32
  headers_per_part : Int32
}

///|
pub extend Limits with Eq::{equal, not_equal}

///|
pub extend Limits with Debug::{to_repr}

///|
/// Default multipart limits: 1000 parts, 1 MiB per part, 16 MiB total body,
/// 16 KiB header block per part, and 128 header fields per part.
pub let limits : Limits = {
  parts: 1000,
  part_size: 1 << 20,
  total_size: 16 << 20,
  header_bytes: 16384,
  headers_per_part: 128,
}

///|
/// Build a bound by naming the fields that differ from the default.
pub fn Limits::new(
  parts~ : Int32 = limits.parts,
  part_size~ : Int32 = limits.part_size,
  total_size~ : Int32 = limits.total_size,
  header_bytes~ : Int32 = limits.header_bytes,
  headers_per_part~ : Int32 = limits.headers_per_part,
) -> Limits {
  { parts, part_size, total_size, header_bytes, headers_per_part, }
}

///|
/// Resolve limits using `@moonknob`'s three-layer merge:
/// `Preset (limits) < Record (base) < Flat (explicit overrides)`.
#callsite(autofill(loc))
pub fn Limits::resolve(
  base? : Limits,
  parts? : Int32,
  part_size? : Int32,
  total_size? : Int32,
  header_bytes? : Int32,
  headers_per_part? : Int32,
  loc~ : SourceLoc,
) -> (Limits, @moonknob.Provenance) {
  let chain = @moonknob.Chain::of(limits, origin=@moonknob.Origin::Preset)
    .layer(@moonknob.Origin::Record("limits"), fn(cur, merge, prov) {
      match base {
        None => cur
        Some(cfg) => {
          let p = merge.pick_traced(
            prov,
            "parts",
            cur.parts,
            @moonknob.Origin::Preset,
            Some(cfg.parts),
            @moonknob.Origin::Record("limits"),
          )
          let ps = merge.pick_traced(
            prov,
            "part_size",
            cur.part_size,
            @moonknob.Origin::Preset,
            Some(cfg.part_size),
            @moonknob.Origin::Record("limits"),
          )
          let ts = merge.pick_traced(
            prov,
            "total_size",
            cur.total_size,
            @moonknob.Origin::Preset,
            Some(cfg.total_size),
            @moonknob.Origin::Record("limits"),
          )
          let hb = merge.pick_traced(
            prov,
            "header_bytes",
            cur.header_bytes,
            @moonknob.Origin::Preset,
            Some(cfg.header_bytes),
            @moonknob.Origin::Record("limits"),
          )
          let hpp = merge.pick_traced(
            prov,
            "headers_per_part",
            cur.headers_per_part,
            @moonknob.Origin::Preset,
            Some(cfg.headers_per_part),
            @moonknob.Origin::Record("limits"),
          )
          {
            parts: p,
            part_size: ps,
            total_size: ts,
            header_bytes: hb,
            headers_per_part: hpp,
          }
        }
      }
    })
    .layer(@moonknob.Origin::here_flat("limits", loc~), fn(cur, merge, prov) {
      let flat = @moonknob.Origin::here_flat("limits", loc~)
      let p = merge.pick_traced(
        prov,
        "parts",
        cur.parts,
        @moonknob.Origin::Preset,
        parts,
        flat,
      )
      let ps = merge.pick_traced(
        prov,
        "part_size",
        cur.part_size,
        @moonknob.Origin::Preset,
        part_size,
        flat,
      )
      let ts = merge.pick_traced(
        prov,
        "total_size",
        cur.total_size,
        @moonknob.Origin::Preset,
        total_size,
        flat,
      )
      let hb = merge.pick_traced(
        prov,
        "header_bytes",
        cur.header_bytes,
        @moonknob.Origin::Preset,
        header_bytes,
        flat,
      )
      let hpp = merge.pick_traced(
        prov,
        "headers_per_part",
        cur.headers_per_part,
        @moonknob.Origin::Preset,
        headers_per_part,
        flat,
      )
      {
        parts: p,
        part_size: ps,
        total_size: ts,
        header_bytes: hb,
        headers_per_part: hpp,
      }
    })
  chain.settle(wins=@moonknob.Wins::Extra, loc~)
}

///|
/// Backpressure signals raised when a configured limit is exceeded (maps to
/// HTTP `413 Content Too Large` or header-limit rejection).
#derive(Eq, Debug)
pub(all) suberror Exceeded {
  /// More parts than allowed.
  Parts(limit~ : Int32)
  /// One part longer than allowed.
  Part(limit~ : Int32, got~ : Int32)
  /// Cumulative body bytes across all parts exceeded `total_size`.
  Total(limit~ : Int32, got~ : Int32)
  /// One part's header block exceeded `header_bytes`.
  HeaderBytes(limit~ : Int32, got~ : Int32)
  /// One part carried more header fields than `headers_per_part`.
  Headers(limit~ : Int32)
}

///|
pub extend Exceeded with Eq::{equal, not_equal}

///|
pub extend Exceeded with Debug::{to_repr}

///|
/// Why a body was not read as valid MIME or exceeded its bounds.
///
/// Limit violations map to `Exceeded` (HTTP `413`) via `to_exceeded()`; syntax
/// and contract violations remain `Refused` (HTTP `400`).
#derive(Eq, Debug)
pub(all) suberror Refused {
  /// More parts than allowed.
  Parts(limit~ : Int32)
  /// One part longer than allowed.
  Part(limit~ : Int32, got~ : Int32)
  /// Cumulative body bytes across all parts exceeded `total_size`.
  Total(limit~ : Int32, got~ : Int32)
  /// One part's header block exceeded `header_bytes`.
  HeaderBytes(limit~ : Int32, got~ : Int32)
  /// One part carried more header fields than `headers_per_part`.
  Headers(limit~ : Int32)
  /// A body that stops making sense at this offset. Only raised under
  /// `strict`; otherwise the parts read so far are returned.
  Malformed(at~ : Int32)
  /// A charset neither shipped nor passed in, by its lower-cased name.
  Charset(name~ : String)
  /// A content type that is not a form encoding, for whoever picks a decoder by
  /// `Content-Type` and was asked to say so.
  NotAForm(content_type~ : String)
  /// A content type that is not `multipart/related`, for the same reason.
  NotRelated(content_type~ : String)
  /// A boundary that cannot delimit the body it was given: not RFC 2046's
  /// bchars, longer than the 70 octets it allows, or already standing inside a
  /// part, where a receiver would split on it.
  Boundary(got~ : String)
}

///|
pub extend Refused with Eq::{equal, not_equal}

///|
pub extend Refused with Debug::{to_repr}

///|
/// Whether this refusal is a quota/limit violation rather than malformed input.
pub fn Refused::is_exceeded(self : Refused) -> Bool {
  self.to_exceeded() is Some(_)
}

///|
/// Extract the structured `Exceeded` signal when this error is a limit breach.
pub fn Refused::to_exceeded(self : Refused) -> Exceeded? {
  match self {
    Parts(limit~) => Some(Exceeded::Parts(limit~))
    Part(limit~, got~) => Some(Exceeded::Part(limit~, got~))
    Total(limit~, got~) => Some(Exceeded::Total(limit~, got~))
    HeaderBytes(limit~, got~) => Some(Exceeded::HeaderBytes(limit~, got~))
    Headers(limit~) => Some(Exceeded::Headers(limit~))
    _ => None
  }
}

///|
/// Suggested HTTP status code: `413` for limit breaches, `400` otherwise.
pub fn Refused::http_status(self : Refused) -> Int32 {
  if self.is_exceeded() {
    413
  } else {
    400
  }
}
