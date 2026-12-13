///|
test "moonapi/di TypedContainer override and scope lifecycle with moontest" {
  let k_dsn = @di.di_key("dsn")
  let m = @di.di_module().provide(k_dsn, _s => "postgres://prod")
  let c = @di.TypedContainer::of([m]).with_value(k_dsn, "sqlite://memory")
  let ctx = @moontest.TestCtx::new(name="moonapi-di", container=c)
  let got = ctx[k_dsn]
  @moontest.expect(got).to_eq("sqlite://memory")
  ctx.close()
}
