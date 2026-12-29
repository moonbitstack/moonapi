///|
/// RFC 9449 OAuth 2.0 DPoP proof verification helper delegating directly to
/// `@mooncred/dpop`.
pub fn verify_dpop_proof(
  proof : StringView,
  htm~ : String,
  htu~ : String,
  alg~ : @jwt.Alg,
  verifier~ : &@spec.Verifier,
  now~ : Int64,
  max_age~ : Int64 = 60L,
  expected_jkt? : String,
  access_token? : String,
  expected_nonce? : String,
  replay? : &@jwt.ReplayStore,
) -> Result[@dpop.DpopProof, @moonasgi.Response] {
  let verified = @dpop.verify_proof(
    proof,
    htm~,
    htu~,
    alg~,
    verifier~,
    now~,
    max_age~,
    expected_jkt?,
    access_token?,
    expected_nonce?,
    replay?,
  ) catch {
    err =>
      return Err(
        @status.json(401, {
          "detail": "Invalid DPoP proof",
          "reason": Json(err.to_repr().to_string()),
        }),
      )
  }
  Ok(verified)
}

///|
/// Extract the `DPoP` HTTP request header if present.
pub fn extract_dpop_header(ctx : @ctx.Context) -> String? {
  ctx.scope.get_header("dpop")
}

///|
/// Compute the RFC 9449 `ath` SHA-256 base64url hash of an access token.
pub fn dpop_access_token_hash(token : StringView) -> String {
  @dpop.access_token_hash(token)
}
