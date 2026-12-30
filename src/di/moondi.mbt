///|
/// Re-export typed `@moondi` primitives as the primary DI kernel of `@moonapi/di`.
/// The retired legacy string-keyed `Container[V]` shim lives in `compat.mbt`.
pub using @moondi {
  type Lifetime,
  type Qualifier,
  type Key,
  type SetKey,
  type MapKey,
  type Module,
  di_module,
}

///|
pub type TypedContainer = @moondi.Container

///|
pub type TypedScope = @moondi.Scope

///|
#callsite(autofill(loc))
pub fn[T] di_key(
  name : String,
  qualifier? : Qualifier,
  loc~ : SourceLoc,
) -> Key[T] {
  match qualifier {
    Some(q) => @moondi.key(name, qualifier=q, loc~)
    None => @moondi.key(name, loc~)
  }
}

///|
pub fn[T] di_set_key(name : String) -> SetKey[T] {
  @moondi.set_key(name)
}

///|
pub fn[K, V] di_map_key(name : String) -> MapKey[K, V] {
  @moondi.map_key(name)
}

///|
/// Track request-scoped cleanup hooks and invoke them strictly in LIFO order.
pub struct TeardownStack {
  hooks : Array[() -> Unit]
}

///|
pub fn TeardownStack::new() -> TeardownStack {
  { hooks: [], }
}

///|
pub fn TeardownStack::push(self : TeardownStack, hook : () -> Unit) -> Unit {
  self.hooks.push(hook)
}

///|
/// Run all registered cleanup hooks in reverse (LIFO) registration order and clear them.
pub fn TeardownStack::close(self : TeardownStack) -> Unit {
  for i = self.hooks.length() - 1; i >= 0; i = i - 1 {
    self.hooks[i]()
  }
  self.hooks.clear()
}

///|
pub fn TeardownStack::length(self : TeardownStack) -> Int32 {
  self.hooks.length()
}
