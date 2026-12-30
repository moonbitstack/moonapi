///|
/// Compatibility facade for the retired legacy string-keyed `Container[V]`.
/// New code should use the typed `@moondi` API re-exported in `moondi.mbt`
/// (`TypedContainer`, `TypedScope`, `di_key`, `di_set_key`, `di_map_key`).
/// LIFO teardown delegates directly to `TeardownStack`.

///|
/// A keyed factory producing a request-scoped value with an optional teardown.
pub(all) struct Provider[V] {
  factory : (Scope[V]) -> V
  teardown : (V, Error?) -> Unit
}

///|
pub fn[V] Provider::new(
  factory : () -> V,
  teardown~ : (V, Error?) -> Unit = (_v, _e) => (),
) -> Provider[V] {
  { factory: _scope => factory(), teardown, }
}

///|
pub fn[V] Provider::scoped(
  factory : (Scope[V]) -> V,
  teardown~ : (V, Error?) -> Unit = (_v, _e) => (),
) -> Provider[V] {
  { factory, teardown, }
}

///|
/// Legacy string-keyed provider registry with override shadowing.
pub(all) struct Container[V] {
  providers : Map[String, Provider[V]]
  overrides : Map[String, Provider[V]]
}

///|
pub fn[V] Container::new() -> Container[V] {
  { providers: Map([]), overrides: Map([]), }
}

///|
pub fn[V] Container::provide(
  self : Container[V],
  key : String,
  factory : () -> V,
  teardown~ : (V, Error?) -> Unit = (_v, _e) => (),
) -> Container[V] {
  self.providers[key] = Provider::new(factory, teardown~)
  self
}

///|
pub fn[V] Container::provide_using(
  self : Container[V],
  key : String,
  factory : (Scope[V]) -> V,
  teardown~ : (V, Error?) -> Unit = (_v, _e) => (),
) -> Container[V] {
  self.providers[key] = Provider::scoped(factory, teardown~)
  self
}

///|
pub fn[V] Container::override_(
  self : Container[V],
  key : String,
  factory : () -> V,
  teardown~ : (V, Error?) -> Unit = (_v, _e) => (),
) -> Container[V] {
  self.overrides[key] = Provider::new(factory, teardown~)
  self
}

///|
pub fn[V] Container::clear_override(self : Container[V], key : String) -> Unit {
  self.overrides.remove(key)
}

///|
pub fn[V] Container::clear_overrides(self : Container[V]) -> Unit {
  self.overrides.clear()
}

///|
fn[V] Container::resolve(self : Container[V], key : String) -> Provider[V]? {
  match self.overrides.get(key) {
    Some(p) => Some(p)
    None => self.providers.get(key)
  }
}

///|
/// Request-scoped cache and LIFO teardown frame backed by `TeardownStack`.
pub struct Scope[V] {
  container : Container[V]
  cache : Map[String, V]
  building : Map[String, Bool]
  teardowns : Array[(Error?) -> Unit]
}

///|
pub fn[V] Container::open_scope(self : Container[V]) -> Scope[V] {
  { container: self, cache: Map([]), building: Map([]), teardowns: [], }
}

///|
pub fn[V] Scope::get(self : Scope[V], key : String) -> V? {
  match self.cache.get(key) {
    Some(v) => Some(v)
    None => {
      if self.building.get(key) is Some(_) {
        return None
      }
      match self.container.resolve(key) {
        None => None
        Some(prov) => {
          self.building[key] = true
          let v = (prov.factory)(self)
          self.building.remove(key)
          self.cache[key] = v
          let td = prov.teardown
          self.teardowns.push(failure => td(v, failure))
          Some(v)
        }
      }
    }
  }
}

///|
/// Execute all recorded teardowns in strict LIFO order via `TeardownStack`.
pub fn[V] Scope::close(self : Scope[V], failure? : Error) -> Unit {
  let stack = TeardownStack::new()
  for hook in self.teardowns {
    stack.push(() => hook(failure))
  }
  self.teardowns.clear()
  stack.close()
}

///|
/// Run `handler` inside a fresh request scope and guarantee LIFO teardown on
/// both normal return and raised error.
pub fn[V] Container::run(
  self : Container[V],
  handler : (Scope[V]) -> @moonasgi.Response raise,
) -> @moonasgi.Response raise {
  let scope = self.open_scope()
  let outcome : Result[@moonasgi.Response, Error] = Ok(handler(scope)) catch {
    err => Err(err)
  }
  match outcome {
    Ok(resp) => {
      scope.close()
      resp
    }
    Err(err) => {
      scope.close(failure=err)
      raise err
    }
  }
}

///|
/// Type-erased dependency container for route-level `App::depends`.
pub struct Deps {
  open : () -> DepsScope
}

///|
pub struct DepsScope {
  resolve : (String) -> Bool
  close : (Error?) -> Unit
}

///|
pub fn[V] Container::erase(self : Container[V]) -> Deps {
  {
    open: () => {
      let scope = self.open_scope()
      {
        resolve: key => scope.get(key) is Some(_),
        close: failure => scope.close(failure?),
      }
    },
  }
}
