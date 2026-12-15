///|
/// Async dependency-result cache backed by `@moonkart/concurrent.AsyncCache`
/// with LRU eviction, optional TTL expiry, and per-key load coalescing.
pub struct CachedResolver[V] {
  cache : @concurrent.AsyncCache[String, V]
}

///|
/// Create a `CachedResolver` with at most `cap` entries and optional `ttl_ms`.
pub fn[V] CachedResolver::new(
  cap~ : Int64 = 256L,
  ttl_ms~ : Int64 = 0L,
  clock? : () -> Int64,
) -> CachedResolver[V] {
  let base = if ttl_ms > 0L {
    @moonkart.lru_cache(cap~, clock?, expiry=@moonkart.ttl(ttl_ms))
  } else {
    @moonkart.lru_cache(cap~, clock?)
  }
  { cache: @concurrent.AsyncCache::new(base), }
}

///|
/// Resolve `key`, coalescing concurrent misses into a single `load` invocation.
pub async fn[V] CachedResolver::resolve(
  self : CachedResolver[V],
  key : String,
  load : async () -> V,
) -> V {
  self.cache.get_with(key, async fn(_k) { load() })
}

///|
/// Remove `key` from the resolver cache. Returns `true` when an entry was present.
pub fn[V] CachedResolver::invalidate(
  self : CachedResolver[V],
  key : String,
) -> Bool {
  self.cache.remove(key)
}

///|
/// Clear every cached dependency result.
pub fn[V] CachedResolver::invalidate_all(self : CachedResolver[V]) -> Unit {
  self.cache.invalidate_all()
}

///|
/// Return hit/miss/eviction counters from the underlying `moonkart` cache.
pub fn[V] CachedResolver::stats(
  self : CachedResolver[V],
) -> @moonkart.CacheStats {
  self.cache.stats()
}

///|
/// Current number of cached entries.
pub fn[V] CachedResolver::size(self : CachedResolver[V]) -> Int64 {
  self.cache.size()
}
