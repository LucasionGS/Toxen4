import "dart:typed_data";

import "package:http/http.dart" as http;

import "../toxen_exception.dart";
import "hue_transport.dart";

/// [HueTransport] for the web, iOS and the tools: not available.
final class NoHueTransport implements HueTransport {
  /// Creates the implementation.
  const NoHueTransport();

  @override
  bool get isAvailable => false;

  @override
  http.Client createBridgeClient(String bridgeIp) => throw _unsupported;

  @override
  http.Client createClient() => throw _unsupported;

  @override
  Future<void> connect({
    required String bridgeIp,
    required String identity,
    required String clientKey,
    required Duration timeout,
  }) => throw _unsupported;

  @override
  Future<void> send(Uint8List frame) => throw _unsupported;

  @override
  Future<bool> isOpen() async => false;

  @override
  Future<void> close() async {}

  static const _unsupported = UnsupportedPlatformException(
    "Philips Hue needs the desktop app. Browsers can't open the UDP stream "
    "the lights use.",
  );
}
