///|
/// Token-bucket rate-limit hoop backed by `@moonward.Bucket`.
pub fn rate_limit_hoop(
  rate_per_sec : Double,
  burst~ : Double = rate_per_sec,
  clock~ : () -> Int64 = () => 0L,
) -> @route.Hoop {
  let bucket = @moonward.Bucket::new(rate_per_sec, burst~, now=clock())
  async fn(
    ctx : @ctx.Context,
    next : async (@ctx.Context) -> @route.Reply,
  ) -> @route.Reply {
    if !bucket.acquire(clock()) {
      return @route.Reply::Buffered(
        @status.json(429, { "detail": "Too Many Requests" }),
      )
    }
    next(ctx)
  }
}

///|
/// Map an HTTP status code to `@moonward.ErrorClass`.
pub fn classify_status(status : Int32) -> @moonward.ErrorClass {
  @moonward.ErrorClass::of_http_status(status)
}
