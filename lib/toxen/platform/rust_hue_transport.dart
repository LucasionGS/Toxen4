import "dart:io";
import "dart:typed_data";

import "package:http/http.dart" as http;
import "package:http/io_client.dart";

import "../../src/rust/api/hue.dart" as native;
import "../toxen_exception.dart";
import "hue_transport.dart";

/// [HueTransport] over `dart:io` for HTTPS and the `toxen_hue` Rust crate
/// for the DTLS stream. Needs `RustLib.init()` to have run.
final class RustHueTransport implements HueTransport {
  /// Creates the implementation.
  const RustHueTransport();

  @override
  bool get isAvailable => true;

  @override
  http.Client createBridgeClient(String bridgeIp) {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      // Bridges serve a self-signed certificate. Toxen3 accepted it for any
      // host; this accepts it for the bridge's own address only.
      ..badCertificateCallback = (certificate, host, port) => host == bridgeIp;
    return IOClient(client);
  }

  @override
  http.Client createClient() =>
      IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 10));

  @override
  Future<void> connect({
    required String bridgeIp,
    required String identity,
    required String clientKey,
    required Duration timeout,
  }) => _run(
    () => native.hueConnect(
      bridgeIp: bridgeIp,
      identity: identity,
      clientKey: clientKey,
      timeoutMs: timeout.inMilliseconds,
    ),
  );

  @override
  Future<void> send(Uint8List frame) =>
      _run(() => native.hueSend(frame: frame));

  @override
  Future<bool> isOpen() async {
    try {
      return await native.hueIsOpen();
    } on Object {
      return false;
    }
  }

  @override
  Future<void> close() async {
    try {
      await native.hueClose();
    } on Object {
      // Best effort; the bridge times a silent stream out after ~10 s
    }
  }

  /// Runs [call] and turns what Rust throws into a [HueException].
  Future<void> _run(Future<void> Function() call) async {
    try {
      await call();
    } on Object catch (error) {
      throw HueException(error.toString(), cause: error);
    }
  }
}
