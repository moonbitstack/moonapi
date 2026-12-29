///|
/// AEAD encrypted cookie session backed by `@mooncrypt/aead/xchacha`.
/// Supports key rotation: the first key seals new cookies, and any key in
/// `keys` may open existing cookies.
pub struct EncryptedSession {
  keys : Array[Bytes]
  aad : Bytes
}

///|
/// Create an `EncryptedSession` from one or more 32-byte keys (newest first).
pub fn EncryptedSession::new(
  keys : Array[Bytes],
  aad~ : Bytes = b"moonapi-session",
) -> EncryptedSession {
  { keys, aad, }
}

///|
/// Seal a session payload with a caller-supplied 24-byte nonce and return a
/// URL-safe base64 token (`nonce || ciphertext`).
pub fn EncryptedSession::seal(
  self : EncryptedSession,
  nonce : BytesView,
  payload : BytesView,
) -> String? {
  guard self.keys is [primary, ..] else { return None }
  guard nonce.length() == 24 else { return None }
  let aead = @xchacha.XChaChaPoly::new(primary[:]) catch { _ => return None }
  let cipher = aead.seal(nonce~, plain=payload, aad=self.aad[:])
  let out = Buffer()
  out.write_bytesview(nonce)
  out.write_bytesview(cipher[:])
  Some(@base64.encode(out.to_bytes()[:], kind=Url, padding=false))
}

///|
/// Open a previously sealed session token, trying each key in rotation order.
/// Returns `None` if the token is malformed or fails authentication.
pub fn EncryptedSession::open(
  self : EncryptedSession,
  token : StringView,
) -> Bytes? {
  let raw = @base64.decode(token, kind=Url, padding=false) catch {
    _ => return None
  }
  if raw.length() < 24 {
    return None
  }
  let nonce = raw[:24]
  let cipher = raw[24:]
  for key in self.keys {
    let aead = @xchacha.XChaChaPoly::new(key[:]) catch { _ => continue }
    let plain = aead.open(nonce~, cipher~, aad=self.aad[:]) catch {
      _ => continue
    }
    return Some(plain)
  }
  None
}
