///|
/// Segment priority used by the compressed radix tree:
/// static literals beat typed params, which beat plain params, which beat wildcards.
#derive(Eq, Debug)
pub(all) enum SegKind {
  Static(String)
  Param(name~ : String, convertor~ : Convertor)
  Wildcard(name~ : String)
}

///|
/// Error raised when two conflicting routes are inserted at the same radix node.
pub(all) suberror RadixConflict {
  RadixConflict(String)
}

///|
/// A node in the compressed segment radix tree.
struct RadixNode[T] {
  literals : Map[String, RadixNode[T]]
  mut param_name : String?
  mut param_conv : Convertor?
  mut param_child : RadixNode[T]?
  mut wild_name : String?
  mut wild_child : RadixNode[T]?
  mut value : T?
}

///|
fn[T] RadixNode::new() -> RadixNode[T] {
  {
    literals: Map([]),
    param_name: None,
    param_conv: None,
    param_child: None,
    wild_name: None,
    wild_child: None,
    value: None,
  }
}

///|
/// Deterministic radix-tree router: static > typed param > plain param > wildcard.
pub struct RadixTree[T] {
  root : RadixNode[T]
}

///|
pub fn[T] RadixTree::new() -> RadixTree[T] {
  { root: RadixNode::new(), }
}

///|
/// Insert `pattern` mapping to `value`. Raises `RadixConflict` if an incompatible
/// parameter or duplicate leaf already occupies the same tree position.
pub fn[T] RadixTree::insert(
  self : RadixTree[T],
  pattern : String,
  value : T,
) -> Unit raise RadixConflict {
  let segs = segments(pattern)
  let mut node = self.root
  for seg in segs {
    if seg.has_prefix("{") && seg.has_suffix("}") {
      let inside = seg.exact_view(start=1, end=seg.length() - 1)
      let (name, conv) = match inside.find(":") {
        Some(k) => {
          let c = Convertor::of(inside.exact_view(start=k + 1)).unwrap_or(Str)
          (inside.exact_view(end=k).to_owned(), c)
        }
        None => (inside.to_owned(), Str)
      }
      if conv is Path {
        match node.wild_name {
          Some(existing) if existing != name =>
            raise RadixConflict(
              "wildcard conflict at `\{pattern}`: `\{existing}` vs `\{name}`",
            )
          _ => ()
        }
        let child = match node.wild_child {
          Some(c) => c
          None => {
            let c = RadixNode::new()
            node.wild_name = Some(name)
            node.wild_child = Some(c)
            c
          }
        }
        node = child
        break
      }
      match node.param_name {
        Some(existing) if existing != name =>
          raise RadixConflict(
            "param conflict at `\{pattern}`: `\{existing}` vs `\{name}`",
          )
        _ => ()
      }
      let child = match node.param_child {
        Some(c) => c
        None => {
          let c = RadixNode::new()
          node.param_name = Some(name)
          node.param_conv = Some(conv)
          node.param_child = Some(c)
          c
        }
      }
      node = child
    } else {
      let child = match node.literals.get(seg) {
        Some(c) => c
        None => {
          let c = RadixNode::new()
          node.literals[seg] = c
          c
        }
      }
      node = child
    }
  }
  if node.value is Some(_) {
    raise RadixConflict("duplicate route pattern: `\{pattern}`")
  }
  node.value = Some(value)
}

///|
/// Match `path` against the radix tree in priority order: static > param > wildcard.
pub fn[T] RadixTree::lookup(
  self : RadixTree[T],
  path : String,
) -> (T, Map[String, String])? {
  let segs = segments(path)
  let params : Map[String, String] = Map([])
  match lookup_at(self.root, segs, 0, params) {
    Some(v) => Some((v, params))
    None => None
  }
}

///|
fn[T] lookup_at(
  node : RadixNode[T],
  segs : Array[String],
  idx : Int32,
  params : Map[String, String],
) -> T? {
  if idx == segs.length() {
    if node.value is Some(v) {
      return Some(v)
    }
    if node.wild_child is Some(wc) && wc.value is Some(v) {
      if node.wild_name is Some(name) {
        params[name] = ""
      }
      return Some(v)
    }
    return None
  }
  let seg = segs[idx]
  // 1. Static literal match (highest priority).
  if node.literals.get(seg) is Some(child) {
    if lookup_at(child, segs, idx + 1, params) is Some(v) {
      return Some(v)
    }
  }
  // 2. Single-segment parameter match (with convertor check).
  if node.param_child is Some(child) && node.param_name is Some(name) {
    let conv = node.param_conv.unwrap_or(Str)
    if seg_fits(conv, seg) {
      params[name] = seg
      if lookup_at(child, segs, idx + 1, params) is Some(v) {
        return Some(v)
      }
      params.remove(name)
    }
  }
  // 3. Catch-all wildcard match (lowest priority).
  if node.wild_child is Some(wc) && wc.value is Some(v) {
    if node.wild_name is Some(name) {
      params[name] = segs[idx:].iter().collect().join("/")
    }
    return Some(v)
  }
  None
}

///|
fn seg_fits(conv : Convertor, seg : String) -> Bool {
  match conv {
    Str | Path => !seg.is_empty()
    Int => !seg.is_empty() && seg.iter().all(c => c >= '0' && c <= '9')
    Float => {
      let mut dots = 0
      !seg.is_empty() &&
      seg
      .iter()
      .all(c => {
        if c == '.' {
          dots += 1
          dots <= 1
        } else {
          c >= '0' && c <= '9'
        }
      })
    }
    Uuid => seg.length() == 36 && is_uuid(seg[:])
  }
}
