import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

import "app_instance.dart";

/// [AppInstance] over the runner's `dev.ionnet.toxen/instance` method
/// channel. The Linux, Windows and Android runners implement it; elsewhere
/// the channel has no handler and this behaves like `NoAppInstance`.
///
/// | Call | Direction | Payload |
/// |---|---|---|
/// | `getLaunchArguments` | Dart → runner | returns `List<String>`; from then on the runner forwards instead of queueing |
/// | `forwardArguments` | runner → Dart | `List<String>`, one later launch |
final class ChannelAppInstance implements AppInstance {
  /// Creates the instance over [channel], or the runner's channel by default.
  ChannelAppInstance({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  /// The channel the runners implement.
  static const channelName = "dev.ionnet.toxen/instance";

  final MethodChannel _channel;
  final _forwarded = StreamController<List<String>>.broadcast();

  @override
  Stream<List<String>> get forwardedArguments => _forwarded.stream;

  @override
  Future<List<String>> launchArguments() async {
    // The runner forwards only after `getLaunchArguments`, so the handler is
    // in place before anything can arrive
    _channel.setMethodCallHandler(_onCall);
    try {
      final arguments = await _channel.invokeMethod<Object?>(
        "getLaunchArguments",
      );
      return _strings(arguments);
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (error) {
      debugPrint("[instance] The runner sent no launch arguments: $error");
      return const [];
    }
  }

  Future<Object?> _onCall(MethodCall call) async {
    switch (call.method) {
      case "forwardArguments":
        final arguments = _strings(call.arguments);
        if (!_forwarded.isClosed) _forwarded.add(arguments);
        return null;
      default:
        throw MissingPluginException("Unknown method ${call.method}.");
    }
  }

  /// The strings in a channel payload. Anything else in it is dropped: the
  /// arguments come from outside the app.
  static List<String> _strings(Object? payload) {
    if (payload is! List) return const [];
    return [
      for (final item in payload)
        if (item is String && item.isNotEmpty) item,
    ];
  }
}
