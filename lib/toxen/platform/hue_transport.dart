import "dart:typed_data";

import "package:http/http.dart" as http;

/// The network parts of Philips Hue (`HUE-*`) that shared code can't reach
/// itself: HTTPS to a bridge with a self-signed certificate, and the
/// Entertainment stream over DTLS on UDP port 2100.
///
/// `RustHueTransport` (`toxen_hue`) on Linux, Windows, macOS and Android;
/// [NoHueTransport] on the web (browsers can't open UDP sockets, as in
/// Toxen3 web), on iOS and in the tools. Exposed as
/// `ToxenPlatform.hueTransport`; `HueManager` is its only user.
abstract interface class HueTransport {
  /// Whether this platform can stream to a bridge. When `false`, there is no
  /// `HueManager` and the Hue tab says why.
  bool get isAvailable;

  /// An HTTP client for the bridge at [bridgeIp]. It accepts the bridge's
  /// self-signed certificate for that address only; every other host is
  /// verified as usual. The caller closes it.
  http.Client createBridgeClient(String bridgeIp);

  /// An HTTP client for public hosts (bridge discovery). The caller closes
  /// it.
  http.Client createClient();

  /// Runs the DTLS handshake with the bridge at [bridgeIp], with [identity]
  /// as the PSK identity and the hex [clientKey] as the key. Closes a stream
  /// that is already open first.
  ///
  /// Throws a `HueException` when the handshake fails or takes longer than
  /// [timeout].
  Future<void> connect({
    required String bridgeIp,
    required String identity,
    required String clientKey,
    required Duration timeout,
  });

  /// Sends one HueStream frame. Throws a `HueException` when the stream is
  /// closed or the bridge dropped it.
  Future<void> send(Uint8List frame);

  /// Whether the stream is open and the bridge still holds it.
  Future<bool> isOpen();

  /// Sends the close_notify and closes the stream, waiting at most 800 ms.
  /// Never throws.
  Future<void> close();
}
