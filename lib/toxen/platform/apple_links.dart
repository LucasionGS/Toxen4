import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

import "../toxen_exception.dart";
import "app_instance.dart";

/// What macOS and iOS hand to the app from outside: `toxen://` links
/// (`DL-01`) and files opened with Toxen from Finder, Files or another app's
/// share sheet (`LIB-08`).
///
/// The native side (`AppDelegate.swift` on macOS, `AppDelegate.swift` and
/// `SceneDelegate.swift` on iOS) keeps every incoming URL until Dart calls
/// [start], so a link that launched the app isn't lost. A file URL goes to
/// [openedFiles] as a path (on iOS already copied into the app's temporary
/// folder, so no security scope is needed), any other URL goes to [links].
///
/// Plugging in: the platform calls [start] during init (safe to call twice)
/// and the deep link handler listens to [links] and [openedFiles] through
/// [AppleAppInstance], so a file or link that launched the app waits in the
/// streams until the handler, and then the shell, is ready. Each stream has
/// one listener and holds events until it is listened to.
///
/// Does nothing on other platforms: [isSupported] is `false`, [start]
/// returns at once and the streams stay silent.
final class AppleLinks {
  /// Creates the bridge over [channel]; tests pass a mock channel.
  AppleLinks({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  /// The one shared bridge.
  static final AppleLinks instance = AppleLinks();

  /// The method channel the Swift side registers.
  static const channelName = "dev.ionnet.toxen/apple_links";

  final MethodChannel _channel;
  final _links = StreamController<Uri>();
  final _files = StreamController<List<String>>();
  bool _isStarted = false;

  /// Whether this build runs on macOS or iOS.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Whether this build can open the system share sheet ([shareFiles]).
  static bool get canShare =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Incoming `toxen://` links, in the order they arrived.
  Stream<Uri> get links => _links.stream;

  /// Absolute paths of the files the system opened with Toxen, one event per
  /// open.
  Stream<List<String>> get openedFiles => _files.stream;

  /// Starts receiving and asks the native side for the URLs it kept. Safe to
  /// call more than once.
  Future<void> start() async {
    if (!isSupported || _isStarted) return;
    _isStarted = true;
    _channel.setMethodCallHandler(_onCall);
    try {
      await _channel.invokeMethod<void>("ready");
    } on PlatformException catch (error) {
      _isStarted = false;
      throw ToxenException(
        "Couldn't connect to the system for links and opened files "
        "(${error.message}). Restart Toxen.",
        cause: error,
      );
    } on MissingPluginException {
      _isStarted = false;
    }
  }

  /// Shows the system share sheet for the files at [paths] (iOS: export a
  /// song or `.txz`). Returns `false` when the sheet can't be shown here.
  Future<bool> shareFiles(List<String> paths) async {
    if (!canShare || paths.isEmpty) return false;
    try {
      await _channel.invokeMethod<void>("share", {"paths": paths});
      return true;
    } on PlatformException catch (error) {
      throw ToxenException(
        "Couldn't open the share sheet (${error.message}).",
        cause: error,
      );
    }
  }

  /// Stops delivering and closes the streams.
  void dispose() {
    _channel.setMethodCallHandler(null);
    // Not awaited: a stream nobody listens to never finishes closing
    unawaited(_links.close());
    unawaited(_files.close());
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method != "open") return null;
    final arguments = call.arguments;
    if (arguments is! Map) return null;
    for (final raw in _strings(arguments["links"])) {
      final uri = Uri.tryParse(raw);
      if (uri != null && !_links.isClosed) _links.add(uri);
    }
    final files = _strings(arguments["files"]);
    if (files.isNotEmpty && !_files.isClosed) _files.add(files);
    return null;
  }

  static List<String> _strings(Object? value) => value is List
      ? [
          for (final item in value)
            if (item is String && item.isNotEmpty) item,
        ]
      : const [];
}

/// The [AppInstance] for macOS and iOS: `toxen://` links come from
/// [AppleLinks.links] instead of launch arguments, since the system hands
/// them to the app delegate. Opened files are forwarded as plain arguments
/// too, so the deep link handler queues them until the shell can import them
/// (a file that launched the app would otherwise be lost before anything
/// listens).
final class AppleAppInstance implements AppInstance {
  /// Creates the instance over [links].
  AppleAppInstance(this.links);

  /// The bridge the links come from.
  final AppleLinks links;

  /// Empty: a link that launched the app arrives on [forwardedArguments]
  /// once [AppleLinks.start] runs, because the native side keeps it.
  @override
  Future<List<String>> launchArguments() async => const [];

  /// Links and opened files, merged in the order they arrive. Listen once.
  @override
  Stream<List<String>> get forwardedArguments => _forwarded ??= _merge();

  Stream<List<String>>? _forwarded;

  Stream<List<String>> _merge() {
    late final StreamController<List<String>> controller;
    final subscriptions = <StreamSubscription<List<String>>>[];
    controller = StreamController<List<String>>(
      onListen: () {
        subscriptions
          ..add(
            links.links
                .map((uri) => [uri.toString()])
                .listen(controller.add, onError: controller.addError),
          )
          ..add(
            links.openedFiles.listen(
              controller.add,
              onError: controller.addError,
            ),
          );
      },
      onCancel: () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
        subscriptions.clear();
      },
    );
    return controller.stream;
  }
}
