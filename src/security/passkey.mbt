///|
/// W3C WebAuthn / FIDO2 Passkey registration check delegating to
/// `@mooncred/webauthn`.
pub fn verify_passkey_registration(
  client_data_json : BytesView,
  attestation_object : BytesView,
  challenge~ : StringView,
  policy~ : @webauthn.RegistrationPolicy,
) -> Result[@webauthn.AuthenticatorData, @moonasgi.Response] {
  let auth = @webauthn.verify_registration(
    client_data_json,
    attestation_object,
    challenge~,
    policy~,
  ) catch {
    err =>
      return Err(
        @status.json(401, {
          "detail": "Passkey registration rejected",
          "reason": Json(err.to_repr().to_string()),
        }),
      )
  }
  Ok(auth)
}

///|
/// W3C WebAuthn / FIDO2 Passkey assertion check delegating to
/// `@mooncred/webauthn`.
pub fn verify_passkey_assertion(
  client_data_json : BytesView,
  authenticator_data : BytesView,
  signature : BytesView,
  challenge~ : StringView,
  verifier~ : &@spec.Verifier,
  policy~ : @webauthn.AssertionPolicy,
) -> Result[@webauthn.AuthenticatorData, @moonasgi.Response] {
  let auth = @webauthn.verify_assertion(
    client_data_json,
    authenticator_data,
    signature,
    challenge~,
    verifier~,
    policy~,
  ) catch {
    err =>
      return Err(
        @status.json(401, {
          "detail": "Passkey assertion rejected",
          "reason": Json(err.to_repr().to_string()),
        }),
      )
  }
  Ok(auth)
}

///|
/// Base64url-encode a raw WebAuthn challenge byte buffer.
pub fn encode_passkey_challenge(raw : BytesView) -> String {
  @webauthn.encode_challenge(raw)
}
