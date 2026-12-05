import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";

import "package:flutter/foundation.dart";
import "package:web/web.dart" as web;

import "../media_session.dart";

/// Reads the image at an artwork [uri] that the browser can't load by
/// itself, or returns `null` when there is none.
typedef ArtworkReader = Future<Uint8List?> Function(Uri uri);

/// The [MediaSession] of the web build, over the browser's
/// `navigator.mediaSession`: metadata and artwork in the browser's media hub
/// and on Android's lock screen, and the media keys. There is no audio focus
/// on web.
///
/// [readArtwork] reads artwork that isn't an `http`, `https`, `data` or
/// `blob` URL. By default it reads `opfs:` paths from the origin private file
/// system (see [readOpfsArtwork]).
MediaSession createWebMediaSession({ArtworkReader? readArtwork}) =>
    WebMediaSession(readArtwork: readArtwork);

/// [MediaSession] over `navigator.mediaSession`.
///
/// The browser extrapolates the position from `setPositionState`, so no
/// refresh is needed. Artwork bytes become a `blob:` URL, which is revoked
/// when the artwork changes or the session is disposed.
final class WebMediaSession implements MediaSession {
  /// Creates the session. Nothing talks to the browser until [start].
  WebMediaSession({ArtworkReader? readArtwork})
    : _readArtwork = readArtwork ?? readOpfsArtwork;

  /// The `MediaSessionAction`s Toxen handles. Browsers that don't know one
  /// throw on `setActionHandler`; those are skipped.
  static const actions = [
    "play",
    "pause",
    "stop",
    "previoustrack",
    "nexttrack",
    "seekto",
    "seekforward",
    "seekbackward",
  ];

  /// How far `seekforward` and `seekbackward` move when the browser doesn't
  /// say.
  static const defaultSeekOffset = Duration(seconds: 10);

  final ArtworkReader _readArtwork;
  final _commands = StreamController<MediaCommand>.broadcast();

  bool _isStarted = false;
  bool _isDisposed = false;

  NowPlaying? _item;
  MediaPlaybackState? _state;

  // Artwork shown for _artworkUri: either the URI itself or a blob URL this
  // session created (_isArtworkOwned), which must be revoked when replaced
  Uri? _artworkUri;
  String? _artworkUrl;
  bool _isArtworkOwned = false;

  // Bumped on every now-playing change, so a slow artwork read for an older
  // song is dropped
  int _itemVersion = 0;

  @override
  bool get isAvailable => hasBrowserMediaSession;

  /// Whether this browser has `navigator.mediaSession`.
  static bool get hasBrowserMediaSession =>
      (web.window.navigator as JSObject).has("mediaSession");

  web.MediaSession get _session => web.window.navigator.mediaSession;

  @override
  Duration? get positionRefreshInterval => null;

  @override
  Stream<MediaCommand> get commands => _commands.stream;

  @override
  Stream<AudioFocusEvent> get focusEvents => const Stream.empty();

  /// The blob or image URL currently shown as artwork, or `null`.
  @visibleForTesting
  String? get artworkUrl => _artworkUrl;

  @override
  Future<void> start() async {
    if (_isStarted || _isDisposed || !isAvailable) return;
    _isStarted = true;
    for (final action in actions) {
      _setActionHandler(
        action,
        ((JSObject details) => _onAction(details)).toJS,
      );
    }
  }

  @override
  Future<void> setNowPlaying(NowPlaying? item) async {
    if (!_isStarted || _isDisposed) return;
    final version = ++_itemVersion;
    _item = item;
    if (item == null) {
      _releaseArtwork();
      _session.metadata = null;
      _session.playbackState = "none";
      _applyPositionState();
      return;
    }

    if (item.artwork != _artworkUri) _releaseArtwork();
    _applyMetadata();
    _applyPositionState();

    final artwork = item.artwork;
    if (artwork == null || artwork == _artworkUri) return;
    final url = await _artworkUrlFor(artwork);
    // A newer song (or none) arrived while the artwork was read
    if (version != _itemVersion || _isDisposed) {
      if (url != null && url.isOwned) web.URL.revokeObjectURL(url.url);
      return;
    }
    if (url == null) return;
    _artworkUri = artwork;
    _artworkUrl = url.url;
    _isArtworkOwned = url.isOwned;
    _applyMetadata();
  }

  @override
  Future<void> setPlayback(MediaPlaybackState state) async {
    if (!_isStarted || _isDisposed) return;
    final wasStopped = _state?.isStopped ?? false;
    _state = state;
    if (!state.hasSong || state.isStopped) {
      // Stopped: leave the browser's media controls until playback restarts
      _session.metadata = null;
      _session.playbackState = "none";
    } else {
      if (wasStopped) _applyMetadata();
      _session.playbackState = state.isPlaying ? "playing" : "paused";
    }
    _applyPositionState();
  }

  @override
  Future<bool> requestFocus() async => true;

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    if (_isStarted) {
      for (final action in actions) {
        _setActionHandler(action, null);
      }
      _session.metadata = null;
      _session.playbackState = "none";
      _setPositionState(null);
    }
    _releaseArtwork();
    await _commands.close();
  }

  /// Turns the browser's [action] into a [MediaCommand] on [commands].
  /// [seekTime] and [seekOffset] are the action details' values in seconds.
  /// The registered handlers call this; tests call it directly, because a
  /// page can't fire its own media session actions.
  @visibleForTesting
  void handleAction(String action, {double? seekTime, double? seekOffset}) {
    if (_isDisposed) return;
    final command = switch (action) {
      "play" => const MediaCommand(MediaAction.play),
      "pause" => const MediaCommand(MediaAction.pause),
      "stop" => const MediaCommand(MediaAction.stop),
      "previoustrack" => const MediaCommand(MediaAction.previous),
      "nexttrack" => const MediaCommand(MediaAction.next),
      "seekto" when seekTime != null => MediaCommand(
        MediaAction.seek,
        position: _clampToSong(_seconds(seekTime)),
      ),
      "seekforward" => MediaCommand(
        MediaAction.seek,
        position: _clampToSong(currentPosition() + _offset(seekOffset)),
      ),
      "seekbackward" => MediaCommand(
        MediaAction.seek,
        position: _clampToSong(currentPosition() - _offset(seekOffset)),
      ),
      _ => null,
    };
    if (command != null) _commands.add(command);
  }

  /// The position the player is at now, extrapolated from the last
  /// [setPlayback] while playing.
  @visibleForTesting
  Duration currentPosition([DateTime? now]) {
    final state = _state;
    if (state == null) return Duration.zero;
    if (!state.isPlaying) return state.position;
    final elapsed = (now ?? DateTime.now()).difference(state.updatedAt);
    if (elapsed.isNegative) return state.position;
    return state.position + elapsed * state.speed;
  }

  //#region Browser calls

  void _onAction(JSObject details) {
    final info = details as _ActionDetails;
    handleAction(
      info.action,
      seekTime: info.seekTime,
      seekOffset: info.seekOffset,
    );
  }

  void _setActionHandler(String action, JSFunction? handler) {
    try {
      _session.setActionHandler(action, handler);
    } catch (error) {
      // Older browsers reject actions they don't know, such as "seekto"
      debugPrint("[media session] No \"$action\" action here: $error");
    }
  }

  void _applyMetadata() {
    final item = _item;
    if (item == null || (_state?.isStopped ?? false)) return;
    final url = _artworkUrl;
    final mime = url == null ? null : _imageMimeType(_artworkUri);
    _session.metadata = web.MediaMetadata(
      web.MediaMetadataInit(
        title: item.title,
        artist: item.artist ?? "",
        album: item.album ?? "",
        artwork: [
          if (url != null)
            mime == null
                ? web.MediaImage(src: url)
                : web.MediaImage(src: url, type: mime),
        ].toJS,
      ),
    );
  }

  /// Sends the position to the browser so it can show and extrapolate a
  /// progress bar. Browsers throw on a position past the duration or a zero
  /// rate, so both are kept in range; with no known length the state is
  /// cleared.
  void _applyPositionState() {
    final state = _state;
    final duration = _item?.duration;
    if (_item == null ||
        state == null ||
        !state.hasSong ||
        state.isStopped ||
        duration == null ||
        duration <= Duration.zero) {
      _setPositionState(null);
      return;
    }
    final position = currentPosition();
    _setPositionState(
      web.MediaPositionState(
        duration: duration.inMicroseconds / Duration.microsecondsPerSecond,
        playbackRate: state.speed > 0 ? state.speed : 1,
        position:
            _clamp(position, duration).inMicroseconds /
            Duration.microsecondsPerSecond,
      ),
    );
  }

  void _setPositionState(web.MediaPositionState? state) {
    try {
      if (state == null) {
        _session.setPositionState();
      } else {
        _session.setPositionState(state);
      }
    } catch (error) {
      // Browsers without position state (older Safari) just show no progress
      debugPrint("[media session] Position not shown: $error");
    }
  }

  //#endregion

  //#region Artwork

  Future<_ArtworkUrl?> _artworkUrlFor(Uri uri) async {
    if (const ["http", "https", "data", "blob"].contains(uri.scheme)) {
      return _ArtworkUrl(uri.toString(), isOwned: false);
    }
    try {
      final bytes = await _readArtwork(uri);
      if (bytes == null || bytes.isEmpty) return null;
      final mime = _imageMimeType(uri);
      final blob = web.Blob(
        [bytes.toJS].toJS,
        mime == null ? web.BlobPropertyBag() : web.BlobPropertyBag(type: mime),
      );
      return _ArtworkUrl(web.URL.createObjectURL(blob), isOwned: true);
    } catch (error) {
      // Missing artwork must never stop the rest of the session
      debugPrint("[media session] Artwork $uri couldn't be read: $error");
      return null;
    }
  }

  void _releaseArtwork() {
    final url = _artworkUrl;
    if (url != null && _isArtworkOwned) web.URL.revokeObjectURL(url);
    _artworkUri = null;
    _artworkUrl = null;
    _isArtworkOwned = false;
  }

  //#endregion

  Duration _offset(double? seconds) =>
      seconds == null || seconds <= 0 ? defaultSeekOffset : _seconds(seconds);

  Duration _clampToSong(Duration position) {
    final duration = _item?.duration;
    if (position.isNegative) return Duration.zero;
    if (duration == null || duration <= Duration.zero) return position;
    return _clamp(position, duration);
  }

  static Duration _seconds(double seconds) => Duration(
    microseconds: (seconds * Duration.microsecondsPerSecond).round(),
  );

  static Duration _clamp(Duration position, Duration duration) {
    if (position.isNegative) return Duration.zero;
    return position > duration ? duration : position;
  }
}

/// Reads an `opfs:` artwork URI (for example `opfs:library/<folder>/bg.png`,
/// or the same path wrapped by `Uri.file`) from the origin private file
/// system. Returns `null` for other URIs and missing files.
Future<Uint8List?> readOpfsArtwork(Uri uri) async {
  final segments = _opfsSegments(uri);
  if (segments == null || segments.isEmpty) return null;
  final storage = web.window.navigator.storage;
  try {
    var folder = await storage.getDirectory().toDart;
    for (final name in segments.take(segments.length - 1)) {
      folder = await folder.getDirectoryHandle(name).toDart;
    }
    final handle = await folder.getFileHandle(segments.last).toDart;
    final file = await handle.getFile().toDart;
    final buffer = await file.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (error) {
    // NotFoundError, TypeMismatchError, SecurityError (no OPFS here)
    debugPrint("[media session] No OPFS file at $uri: $error");
    return null;
  }
}

/// The OPFS path segments of [uri], or `null` when it isn't an `opfs:` path.
List<String>? _opfsSegments(Uri uri) {
  if (uri.scheme == "opfs") {
    return uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
  }
  if (uri.scheme == "file" || uri.scheme.isEmpty) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    // Uri.file("opfs:library/…") keeps "opfs:library" as its first segment
    if (segments.isEmpty || !segments.first.startsWith("opfs:")) return null;
    final first = segments.first.substring("opfs:".length);
    return [if (first.isNotEmpty) first, ...segments.skip(1)];
  }
  return null;
}

/// The MIME type of an image by its extension, or `null` when unknown.
String? _imageMimeType(Uri? uri) {
  final path = uri?.path.toLowerCase() ?? "";
  final dot = path.lastIndexOf(".");
  if (dot < 0) return null;
  return switch (path.substring(dot)) {
    ".png" => "image/png",
    ".jpg" || ".jpeg" => "image/jpeg",
    ".gif" => "image/gif",
    ".webp" => "image/webp",
    ".bmp" => "image/bmp",
    ".avif" => "image/avif",
    ".svg" => "image/svg+xml",
    _ => null,
  };
}

/// An artwork URL and whether this session created it (and must revoke it).
final class _ArtworkUrl {
  const _ArtworkUrl(this.url, {required this.isOwned});

  final String url;
  final bool isOwned;
}

/// `MediaSessionActionDetails`, which `package:web` doesn't declare.
extension type _ActionDetails(JSObject _) implements JSObject {
  external String get action;
  external double? get seekOffset;
  external double? get seekTime;
}
