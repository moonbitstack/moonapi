///|
/// Web route response cache backed by `@moonkart/concurrent.AsyncCache`.
///
/// Only idempotent `GET` and `HEAD` requests whose handler returns a buffered
/// 2xx `@moonasgi.Response` are cached; non-2xx and streaming replies pass through
/// uncached.
pub struct ResponseCache {
  cache : @concurrent.AsyncCache[String, @moonasgi.Response]
  key_of : (@ctx.Context) -> String
}

///|
fn default_cache_key(ctx : @ctx.Context) -> String {
  let query = @utf8.decode_lossy(ctx.request.query_string[:])
  if query == "" {
    ctx.request.http_method + " " + ctx.request.path
  } else {
    ctx.request.http_method + " " + ctx.request.path + "?" + query
  }
}

///|
/// Create a `ResponseCache` with LRU capacity `cap`, optional `ttl_ms`, custom
/// `clock`, and optional request cache-key function `key_of`.
pub fn ResponseCache::new(
  cap~ : Int64 = 256L,
  ttl_ms~ : Int64 = 0L,
  clock? : () -> Int64,
  key_of? : (@ctx.Context) -> String,
) -> ResponseCache {
  let base = if ttl_ms > 0L {
    @moonkart.lru_cache(cap~, clock?, expiry=@moonkart.ttl(ttl_ms))
  } else {
    @moonkart.lru_cache(cap~, clock?)
  }
  {
    cache: @concurrent.AsyncCache::new(base),
    key_of: key_of.unwrap_or(default_cache_key),
  }
}

///|
/// Middleware hoop that serves cached 2xx responses for `GET` and `HEAD` routes.
pub fn ResponseCache::hoop(self : ResponseCache) -> @route.Hoop {
  async fn(
    ctx : @ctx.Context,
    next : async (@ctx.Context) -> @route.Reply,
  ) -> @route.Reply {
    if ctx.request.http_method != "GET" && ctx.request.http_method != "HEAD" {
      return next(ctx)
    }
    let key = (self.key_of)(ctx)
    let passthrough : Ref[@route.Reply?] = Ref(None)
    let hit = self.cache.try_get_with(key, async fn(_k) {
      let reply = next(ctx)
      match reply {
        Buffered(resp) if resp.status >= 200 && resp.status < 300 => Some(resp)
        other => {
          passthrough.val = Some(other)
          None
        }
      }
    })
    match hit {
      Some(resp) => @route.Reply::Buffered(resp)
      None =>
        match passthrough.val {
          Some(reply) => reply
          None => next(ctx)
        }
    }
  }
}

///|
/// Remove a cached response by key.
pub fn ResponseCache::invalidate(self : ResponseCache, key : String) -> Bool {
  self.cache.remove(key)
}

///|
/// Clear every cached response.
pub fn ResponseCache::invalidate_all(self : ResponseCache) -> Unit {
  self.cache.invalidate_all()
}

///|
/// Return hit/miss/eviction counters from the underlying `moonkart` cache.
pub fn ResponseCache::stats(self : ResponseCache) -> @moonkart.CacheStats {
  self.cache.stats()
}

///|
/// Current number of cached responses.
pub fn ResponseCache::size(self : ResponseCache) -> Int64 {
  self.cache.size()
}
