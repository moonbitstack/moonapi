///|
pub fn refill_tokens(
  tokens : Int32,
  added : Int32,
  capacity : Int32,
) -> Int32 where {
  proof_require: valid_token_bucket(tokens, capacity) && added >= 0,
  proof_ensure: r => r >= tokens && r <= capacity,
} {
  if tokens + added > capacity {
    capacity
  } else {
    tokens + added
  }
}

///|
#proof_pure
pub fn route_priority(static_segs : Int32, param_segs : Int32) -> Int32 {
  static_segs * 100 - param_segs
}

///|
pub fn clamp_route_depth(
  depth : Int32,
) -> Int32 where {
  proof_ensure: r => r >= 0 && r <= 64,
} {
  if depth < 0 {
    0
  } else if depth > 64 {
    64
  } else {
    depth
  }
}

///|
pub fn refill_zero_preserves(
  tokens : Int32,
  capacity : Int32,
) -> Int32 where {
  proof_require: tokens >= 0 && capacity >= 0 && tokens <= capacity,
  proof_ensure: r => r == tokens,
} {
  if tokens + 0 > capacity {
    capacity
  } else {
    tokens + 0
  }
}

///|
/// Radix-tree priority law: for any matching depth, static (2) strictly beats
/// param (1), which strictly beats wildcard (0).
pub fn radix_static_beats_param_beats_wildcard(
  static_score : Int32,
  param_score : Int32,
  wild_score : Int32,
) -> Int32 where {
  proof_require: static_score == 2 && param_score == 1 && wild_score == 0,
  proof_ensure: r => r == 1,
} {
  if static_score > param_score && param_score > wild_score {
    1
  } else {
    0
  }
}

///|
/// URL fill/bind roundtrip law: reconstructing a segment index from offset and
/// restoring the offset preserves the exact parameter slot identity.
pub fn url_for_bind_roundtrip(
  base : Int32,
  slot : Int32,
) -> Int32 where {
  proof_require: base >= 0 && slot >= 0 && base <= 1000 && slot <= 1000,
  proof_ensure: r => r == slot,
} {
  let encoded = base + slot
  encoded - base
}

///|
/// LIFO teardown law: closing the top hook of a non-empty scope stack
/// strictly decrements depth and keeps it non-negative.
pub fn di_scope_lifo_teardown(
  depth : Int32,
) -> Int32 where {
  proof_require: depth > 0 && depth <= 1024,
  proof_ensure: r => r == depth - 1 && r >= 0,
} {
  depth - 1
}

///|
/// Idempotency mismatch law: if a cached request fingerprint differs from the
/// incoming fingerprint, the guard refuses with HTTP 422.
pub fn idempotency_payload_mismatch_refused(
  stored_hash : Int32,
  incoming_hash : Int32,
) -> Int32 where {
  proof_require: stored_hash != incoming_hash,
  proof_ensure: r => r == 422,
} {
  if stored_hash == incoming_hash {
    200
  } else {
    422
  }
}

///|
/// HTTP status class law: every standard status code in 100..599 maps to a
/// class digit strictly in 1..5.
pub fn http_status_class_bounds(
  code : Int32,
) -> Int32 where {
  proof_require: code >= 100 && code <= 599,
  proof_ensure: r => r >= 1 && r <= 5,
} {
  code / 100
}

///|
/// Route specificity law: replacing one parameter segment with a static segment
/// at the same total depth strictly increases `route_priority` by 101.
pub fn route_static_dominates_param(
  static_segs : Int32,
  param_segs : Int32,
) -> Int32 where {
  proof_require: static_segs >= 0 &&
  param_segs >= 1 &&
  static_segs <= 32 &&
  param_segs <= 32,
  proof_ensure: r => r == 101,
} {
  (static_segs + 1) * 100 - (param_segs - 1) - (static_segs * 100 - param_segs)
}

///|
/// Retry-After clamp law: bounding a retry delay into `[0, max_wait]` always
/// yields a non-negative delay no larger than `max_wait`.
pub fn retry_delay_clamped(
  delay : Int32,
  max_wait : Int32,
) -> Int32 where {
  proof_require: max_wait >= 0,
  proof_ensure: r => r >= 0 && r <= max_wait,
} {
  if delay < 0 {
    0
  } else if delay > max_wait {
    max_wait
  } else {
    delay
  }
}
