///|
/// Re-export typed `@moondi` primitives natively inside `@moonapi/di` alongside
/// the legacy `Container[V]` / `Provider[V]` / `Scope[V]` API.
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
