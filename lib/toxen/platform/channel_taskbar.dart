import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

import "taskbar.dart";

/// [Taskbar] over the Windows runner's `dev.ionnet.toxen/taskbar` method
/// channel (`windows/runner/taskbar_controls.cpp`).
///
/// | Call | Direction | Payload |
/// |---|---|---|
/// | `setPlaying` | Dart → runner | `{playing: bool, hasSong: bool}` |
/// | `setProgress` | Dart → runner | `{state: "none" \| "normal" \| "paused", value: double}` |
/// | `buttonPressed` | runner → Dart | `"previous"`, `"playPause"` or `"next"` |
final class ChannelTaskbar implements Taskbar {
  /// Creates the taskbar over [channel], or the runner's channel by default.
  ChannelTaskbar({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_onCall);
  }

  /// The channel the Windows runner implements.
  static const channelName = "dev.ionnet.toxen/taskbar";

  final MethodChannel _channel;
  final _presses = StreamController<TaskbarButton>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  Stream<TaskbarButton> get buttonPresses => _presses.stream;

  @override
  Future<void> setPlaying({required bool playing, required bool hasSong}) =>
      _invoke("setPlaying", {"playing": playing, "hasSong": hasSong});

  @override
  Future<void> setProgress(double? progress, {bool paused = false}) {
    if (progress == null) return _invoke("setProgress", {"state": "none"});
    return _invoke("setProgress", {
      "state": paused ? "paused" : "normal",
      "value": progress.clamp(0.0, 1.0),
    });
  }

  /// Calls the runner. The taskbar is cosmetic, so a failure is logged and
  /// never reaches the player.
  Future<void> _invoke(String method, Map<String, Object?> arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      return;
    } on PlatformException catch (error) {
      debugPrint("[taskbar] $method failed: $error");
    }
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method != "buttonPressed") {
      throw MissingPluginException("Unknown method ${call.method}.");
    }
    final button = switch (call.arguments) {
      "previous" => TaskbarButton.previous,
      "playPause" => TaskbarButton.playPause,
      "next" => TaskbarButton.next,
      _ => null,
    };
    if (button != null && !_presses.isClosed) _presses.add(button);
    return null;
  }
}
