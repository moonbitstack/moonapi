///|
/// A typed W3C WebTransport session layered on `@moonasgi.WebTransportScope`.
pub struct WebTransportSession {
  scope : @moonasgi.WebTransportScope
  receive : @moonasgi.Receive
  send : @moonasgi.Send
  params : Map[String, String]
  mut accepted : Bool
  mut closed : Bool
}

///|
pub fn WebTransportSession::new(
  scope : @moonasgi.WebTransportScope,
  receive : @moonasgi.Receive,
  send : @moonasgi.Send,
  params~ : Map[String, String] = {},
) -> WebTransportSession {
  { scope, receive, send, params, accepted: false, closed: false, }
}

///|
pub fn WebTransportSession::path(self : WebTransportSession) -> String {
  self.scope.path
}

///|
pub fn WebTransportSession::param(
  self : WebTransportSession,
  name : String,
) -> String? {
  self.params.get(name)
}

///|
pub fn WebTransportSession::header(
  self : WebTransportSession,
  name : String,
) -> String? {
  self.scope.get_header(name)
}

///|
pub fn WebTransportSession::is_accepted(self : WebTransportSession) -> Bool {
  self.accepted
}

///|
pub fn WebTransportSession::is_closed(self : WebTransportSession) -> Bool {
  self.closed
}

///|
/// Accept the incoming WebTransport session handshake.
pub async fn WebTransportSession::accept(self : WebTransportSession) -> Unit {
  if !self.accepted && !self.closed {
    self.accepted = true
    (self.send)(WebTransportAccept)
  }
}

///|
/// Reject the session before acceptance with an HTTP status code.
pub async fn WebTransportSession::deny(
  self : WebTransportSession,
  status : Int32,
  reason~ : String = "Forbidden",
) -> Unit {
  if !self.closed {
    self.closed = true
    (self.send)(WebTransportClose(code=status.to_int64(), reason~))
  }
}

///|
/// Send an unreliable WebTransport datagram payload.
pub async fn WebTransportSession::send_datagram(
  self : WebTransportSession,
  data : Bytes,
) -> Unit {
  (self.send)(WebTransportDatagramSend(data~))
}

///|
/// Close the WebTransport session with an application error code and reason.
pub async fn WebTransportSession::close(
  self : WebTransportSession,
  error_code~ : Int32 = 0,
  reason~ : String = "",
) -> Unit {
  if !self.closed {
    self.closed = true
    (self.send)(WebTransportClose(code=error_code.to_int64(), reason~))
  }
}

///|
/// Handler function for a WebTransport route.
pub type WtHandler = async (WebTransportSession) -> Unit
