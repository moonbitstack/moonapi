///|
/// Stored state for an `Idempotency-Key` entry.
pub(all) enum IdempotencyEntry {
  InFlight(hash~ : Bytes)
  Done(hash~ : Bytes, response~ : @moonasgi.Response)
}

///|
/// Open storage contract for IETF `Idempotency-Key` middleware.
pub(open) trait IdempotencyStore {
  fn get(Self, key : String) -> IdempotencyEntry?
  fn put(Self, key : String, entry : IdempotencyEntry) -> Unit
  fn remove(Self, key : String) -> Unit
}

///|
/// In-memory `IdempotencyStore` backed by a `Map`.
pub struct MemoryIdempotencyStore {
  entries : Map[String, IdempotencyEntry]
}

///|
pub fn MemoryIdempotencyStore::new() -> MemoryIdempotencyStore {
  { entries: Map([]), }
}

///|
pub impl IdempotencyStore for MemoryIdempotencyStore with fn get(self, key) {
  self.entries.get(key)
}

///|
pub impl IdempotencyStore for MemoryIdempotencyStore with fn put(
  self,
  key,
  entry,
) {
  self.entries[key] = entry
}

///|
pub impl IdempotencyStore for MemoryIdempotencyStore with fn remove(self, key) {
  self.entries.remove(key)
}

///|
pub extend MemoryIdempotencyStore with IdempotencyStore::{get, put, remove}

///|
/// IETF `Idempotency-Key` middleware hoop:
/// - Missing header passes through untouched.
/// - Same key in-flight returns `409 Conflict`.
/// - Same key with a different SHA-256 body fingerprint returns `422`.
/// - Same key with matching body replays the stored buffered response.
pub fn idempotency_hoop(store : &IdempotencyStore) -> @route.Hoop {
  async fn(
    ctx : @ctx.Context,
    next : async (@ctx.Context) -> @route.Reply,
  ) -> @route.Reply {
    let key = match ctx.scope.get_header("idempotency-key") {
      Some(v) if !v.is_empty() => v
      _ => return next(ctx)
    }
    let body_hash = @sha2.hash(ctx.request.body[:])
    match store.get(key) {
      Some(InFlight(hash~)) =>
        if hash == body_hash {
          return @route.Reply::Buffered(
            @status.json(409, {
              "detail": "Request with this Idempotency-Key is already in flight",
            }),
          )
        } else {
          return @route.Reply::Buffered(
            @status.json(422, {
              "detail": "Idempotency-Key reused with a different request payload",
            }),
          )
        }
      Some(Done(hash~, response~)) =>
        if hash == body_hash {
          return @route.Reply::Buffered(response)
        } else {
          return @route.Reply::Buffered(
            @status.json(422, {
              "detail": "Idempotency-Key reused with a different request payload",
            }),
          )
        }
      None => ()
    }
    store.put(key, InFlight(hash=body_hash))
    let reply = next(ctx)
    match reply {
      Buffered(resp) => store.put(key, Done(hash=body_hash, response=resp))
      Streamed(_) => store.remove(key)
    }
    reply
  }
}
