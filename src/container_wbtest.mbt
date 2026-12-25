///|
test "App::use_container attaches and returns typed moondi container" {
  let app = App::new()
  assert_eq(app.container() is None, true)
  let key : @di.Key[String] = @di.di_key("api.greeting")
  let mod_ = @di.di_module().provide(key, _ => "hello", lifetime=Singleton)
  let container = @di.TypedContainer::of([mod_])
  app.use_container(container)
  guard app.container() is Some(got) else { fail("expected container") }
  got.run(scope => assert_eq(scope[key], "hello"))
}
