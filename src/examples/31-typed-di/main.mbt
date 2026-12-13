///|
fn main {
  let ok_key : @moondi.Key[Int32] = @moondi.key("api.ok_status")
  let mod_ = @moondi.di_module().provide(
    ok_key,
    _ => @moonapi.HTTP_100_CONTINUE,
    lifetime=Singleton,
  )
  let container = @moondi.Container::of([mod_])
  container.run(scope => {
    let code = scope[ok_key]
    println("moonapi 31-typed-di: status=\{code}")
  })
}
