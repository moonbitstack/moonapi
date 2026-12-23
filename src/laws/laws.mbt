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
