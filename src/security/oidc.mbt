///|
/// Parsed OpenID Connect Discovery metadata (`.well-known/openid-configuration`).
#derive(Eq, Debug)
pub(all) struct OidcMetadata {
  issuer : String
  authorization_endpoint : String
  token_endpoint : String
  jwks_uri : String
}

///|
/// Parse an OIDC discovery JSON document.
pub fn parse_oidc_metadata(doc : Json) -> OidcMetadata? {
  guard doc is Object(m) else { return None }
  guard m.get("issuer") is Some(String(issuer)) else { return None }
  guard m.get("authorization_endpoint") is Some(String(authorization_endpoint)) else {
    return None
  }
  guard m.get("token_endpoint") is Some(String(token_endpoint)) else {
    return None
  }
  guard m.get("jwks_uri") is Some(String(jwks_uri)) else { return None }
  Some({ issuer, authorization_endpoint, token_endpoint, jwks_uri, })
}

///|
/// Compute an RFC 7636 PKCE `S256` code challenge from `code_verifier`.
pub fn pkce_s256_challenge(verifier : String) -> String {
  let digest = @sha2.hash(@utf8.encode(verifier))
  @base64.encode(digest[:], kind=Url, padding=false)
}

///|
/// Verify an RFC 7636 PKCE `S256` `code_verifier` against a stored challenge.
pub fn verify_pkce_s256(verifier : String, challenge : String) -> Bool {
  pkce_s256_challenge(verifier) == challenge
}
