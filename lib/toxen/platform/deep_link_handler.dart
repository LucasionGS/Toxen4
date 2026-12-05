import "dart:async";

import "package:flutter/foundation.dart";

import "app_instance.dart";

/// Routes `toxen://` links and file paths that reach the app from outside
/// (`DL-02`, `DL-03`, `DL-05`, `DSK-04`): the launch arguments and the ones a
/// second launch forwarded through [AppInstance]. The port of Toxen3's
/// `DeepLink.ts` and the `second-instance` handler in `main.ts`.
///
/// Links come from the website or any other app, so they are untrusted:
/// [parse] accepts only well-formed links and everything else is ignored.
///
/// | Link | Does |
/// |---|---|
/// | `toxen://open` | Nothing more than focusing the window (the runner already did) |
/// | `toxen://premium` | Calls [onPremium]: the account UI refreshes the account and opens the storage and upgrade settings |
///
/// `toxen://extension/<storeId>` (`DL-04`) is dropped with extensions and is
/// ignored like any unknown link. Premium links and file paths that arrive
/// before [onPremium] or [onFiles] is set wait until it is (`DL-02`: queue
/// until ready).
final class DeepLinkHandler {
  /// Creates the handler over [instance]. Nothing is read until [start].
  DeepLinkHandler(this.instance);

  /// The link scheme, with its separator.
  static const scheme = "toxen://";

  /// Longer links are ignored, as in Toxen3.
  static const maxLength = 2048;

  /// Where the arguments come from.
  final AppInstance instance;

  StreamSubscription<List<String>>? _subscription;
  int _pendingPremium = 0;
  final List<String> _pendingFiles = [];

  //#region Hooks

  FutureOr<void> Function()? _onPremium;
  void Function(List<String> paths)? _onFiles;

  /// Called for each `toxen://premium` link, after a purchase in the
  /// browser. The account UI sets it once it can refresh the account and
  /// open the storage and upgrade settings (Toxen3 `DeepLink.handlePremium`).
  /// Links that arrived while it was `null` run as soon as it is set.
  FutureOr<void> Function()? get onPremium => _onPremium;
  set onPremium(FutureOr<void> Function()? callback) {
    _onPremium = callback;
    if (callback == null) return;
    while (_pendingPremium > 0) {
      _pendingPremium--;
      _runPremium(callback);
    }
  }

  /// Called with the absolute file paths a launch was given ("Open with
  /// Toxen"). Toxen3 ignored them; the shell can set this to import them
  /// like dropped files. Paths that arrived while it was `null` are handed
  /// over as soon as it is set.
  void Function(List<String> paths)? get onFiles => _onFiles;
  set onFiles(void Function(List<String> paths)? callback) {
    _onFiles = callback;
    if (callback == null || _pendingFiles.isEmpty) return;
    final paths = List<String>.of(_pendingFiles);
    _pendingFiles.clear();
    callback(paths);
  }

  //#endregion

  /// Starts listening for forwarded launches, then handles the launch
  /// arguments. Called once, from `bootstrap.dart`.
  Future<void> start() async {
    _subscription ??= instance.forwardedArguments.listen(handleArguments);
    handleArguments(await instance.launchArguments());
  }

  /// Stops listening for forwarded launches.
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  /// Handles one launch's [arguments]: each `toxen://` link is routed, and
  /// the rest are file paths for [onFiles]. A launch that carries a link has
  /// its file paths ignored: protocol launches never pass files, and a
  /// crafted link could otherwise smuggle extra arguments through the
  /// `"exe" "%1"` registration.
  void handleArguments(List<String> arguments) {
    final files = <String>[];
    var hasLink = false;
    for (final argument in arguments) {
      if (isDeepLink(argument)) {
        hasLink = true;
        handle(argument);
      } else if (!argument.startsWith("-")) {
        files.add(argument);
      }
    }
    if (hasLink || files.isEmpty) return;
    debugPrint("[deep link] ${files.length} file(s) to open");
    final callback = _onFiles;
    if (callback == null) {
      _pendingFiles.addAll(files);
    } else {
      callback(files);
    }
  }

  /// Runs the link [url]. Unknown or malformed links are ignored.
  void handle(String url) {
    final action = parse(url);
    switch (action) {
      case null:
        debugPrint("[deep link] Ignoring an unrecognized toxen:// link.");
      case DeepLinkAction.open:
        debugPrint("[deep link] open");
      case DeepLinkAction.premium:
        debugPrint("[deep link] premium");
        final callback = _onPremium;
        if (callback == null) {
          _pendingPremium++;
        } else {
          _runPremium(callback);
        }
    }
  }

  void _runPremium(FutureOr<void> Function() callback) {
    unawaited(
      Future.sync(callback).catchError((Object error) {
        debugPrint("[deep link] The premium link failed: $error");
      }),
    );
  }

  /// Whether [argument] is a `toxen://` link (any case), as Toxen3's
  /// `findDeepLinks` decides.
  static bool isDeepLink(String argument) =>
      argument.toLowerCase().startsWith(scheme);

  /// Parses a `toxen://` link the way Toxen3 does: the query and fragment
  /// are ignored, surrounding slashes are trimmed, and the action is
  /// case-insensitive.
  ///
  /// Returns `null` when [url] isn't a recognized, well-formed link: longer
  /// than [maxLength], another scheme, an unknown action, or extra path
  /// segments (`toxen://open/x`).
  static DeepLinkAction? parse(String url) {
    if (url.length > maxLength || !isDeepLink(url)) return null;
    final path = url
        .substring(scheme.length)
        .split(RegExp("[?#]"))
        .first
        .replaceAll(RegExp(r"^/+|/+$"), "");
    final segments = path.split("/");
    if (segments.length != 1) return null;
    switch (segments.first.toLowerCase()) {
      case "open":
        return DeepLinkAction.open;
      case "premium":
        return DeepLinkAction.premium;
      default:
        return null;
    }
  }
}

/// A `toxen://` link that passed [DeepLinkHandler.parse].
enum DeepLinkAction {
  /// `toxen://open`: bring Toxen forward.
  open,

  /// `toxen://premium`: a purchase finished in the browser.
  premium,
}
