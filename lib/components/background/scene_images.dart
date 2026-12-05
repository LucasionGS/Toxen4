import "dart:async";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:path/path.dart" as p;

import "../../toxen/backgrounds.dart";
import "../../toxen/platform/folder_access.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/theme/themes.dart";
import "../../toxen/toxen_exception.dart";
import "../../toxen/video/scene_video.dart";

/// Decoded images of the background scene: background sources, files of the
/// playing song (`songImage` style options, storyboard assets, rainfall
/// drops), absolute paths and the logo.
///
/// Images of a song are kept while it plays and dropped when another starts
/// ([retainSong]). One image is kept per song file: when the song is saved
/// ([Song.hash] changes) the file is read again and the old image is shown
/// until the new one has loaded, then freed. Lookups are synchronous and
/// return null while an image first loads, so a painter can ask every frame.
/// Every image is decoded at most [maxDimension] px on its long edge.
final class SceneImages {
  /// Creates the cache. Files outside song folders are read through
  /// [platform].
  SceneImages(this.platform);

  /// Longest edge an image is decoded at, px.
  static const maxDimension = 3840;

  /// Asset of the logo the "With Logo" styles draw.
  static const logoAsset = "assets/images/toxen.png";

  /// Opens folders for default backgrounds and absolute image paths.
  final ToxenPlatform platform;

  final Map<String, _Entry> _songImages = {}; // "uid:relPath"
  final Map<String, _Entry> _absoluteImages = {};
  final Map<String, FolderAccess> _folders = {};
  String? _retainedUid;
  _Entry? _logo;
  bool _isDisposed = false;

  /// The logo, or null until it has loaded.
  ui.Image? get logo {
    final entry = _logo ??= _Entry(_decodeAsset(logoAsset));
    return entry.image;
  }

  /// The file [relPath] of [song], or null while it loads or when it can't
  /// be read. Starts loading on the first call.
  ui.Image? songImage(Song song, String relPath) =>
      _songEntry(song, relPath).image;

  /// Starts loading [relPaths] of [song] (storyboard assets, `BG-09`).
  void preload(Song song, Iterable<String> relPaths) {
    for (final relPath in relPaths) {
      _songEntry(song, relPath);
    }
  }

  /// The image at the absolute [path] (the global rainfall drop), or null
  /// while it loads or when it can't be read.
  ui.Image? absoluteImage(String path) {
    final entry = _absoluteImages[path] ??= _Entry(
      _decodeBytes(() => _readAbsolute(path)),
    );
    return entry.image;
  }

  /// Drops the images of every song but [song].
  void retainSong(Song? song) {
    final uid = song?.uid;
    if (uid == _retainedUid) return;
    _retainedUid = uid;
    final prefix = uid == null ? null : "$uid:";
    _songImages.removeWhere((key, entry) {
      final drop = prefix == null || !key.startsWith(prefix);
      if (drop) entry.dispose();
      return drop;
    });
  }

  /// Loads [source] and returns an image the caller owns and disposes, or
  /// null when it can't be read or decoded. A video background is null
  /// without being read: the video layer plays it (`BG-08`), and the next
  /// candidate shows underneath.
  Future<ui.Image?> loadBackground(BackgroundSource source) async {
    if (isVideoBackground(source)) return null;
    switch (source) {
      case SongBackgroundSource(:final song, :final relPath):
        final entry = _songEntry(song, relPath);
        await entry.future;
        // Null when the entry was dropped while loading
        return entry.image?.clone();
      case PlaylistBackgroundSource():
        final library = SongLibrary.storage?.libraryPath;
        if (library == null) return null;
        return _decodeBytes(() => _folder(library).readBytes(source.relPath));
      case DefaultBackgroundSource(:final location):
        if (source.isUrl) return null;
        return _decodeBytes(() => _readAbsolute(location));
      case ThemeBackgroundSource(:final theme, :final relPath):
        return _decodeBytes(() => Themes.readImage(theme, relPath));
      case BuiltInBackgroundSource():
        return _decodeAsset(BuiltInBackgroundSource.asset);
    }
  }

  _Entry _songEntry(Song song, String relPath) {
    final key = "${song.uid}:$relPath";
    final current = _songImages[key];
    if (current != null && current.hash == song.hash) return current;
    return _songImages[key] = _Entry(
      _decodeBytes(() async {
        final storage = song.storage;
        return storage?.readBytes(song, relPath);
      }),
      hash: song.hash,
      previous: current,
    );
  }

  Future<Uint8List?> _readAbsolute(String path) {
    final folder = _folder(p.dirname(path));
    return folder.readBytes(p.basename(path));
  }

  FolderAccess _folder(String path) =>
      _folders[path] ??= platform.openFolder(path, readOnly: true);

  Future<ui.Image?> _decodeAsset(String asset) => _decodeBytes(() async {
    final data = await rootBundle.load(asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  });

  /// Reads and decodes; a missing, unreadable or undecodable file is null.
  Future<ui.Image?> _decodeBytes(Future<Uint8List?> Function() read) async {
    try {
      final bytes = await read();
      if (bytes == null || bytes.isEmpty || _isDisposed) return null;
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: _targetSize,
      );
      try {
        final frame = await codec.getNextFrame();
        if (_isDisposed) {
          frame.image.dispose();
          return null;
        }
        return frame.image;
      } finally {
        codec.dispose();
      }
    } on ToxenException {
      return null;
    } on Exception {
      return null;
    }
  }

  static ui.TargetImageSize _targetSize(int width, int height) {
    final longest = width > height ? width : height;
    if (longest <= maxDimension) return ui.TargetImageSize();
    return width >= height
        ? ui.TargetImageSize(width: maxDimension)
        : ui.TargetImageSize(height: maxDimension);
  }

  /// How many song files have an image loaded or loading.
  @visibleForTesting
  int get songImageCount => _songImages.length;

  /// Frees every image.
  void dispose() {
    _isDisposed = true;
    for (final entry in _songImages.values) {
      entry.dispose();
    }
    for (final entry in _absoluteImages.values) {
      entry.dispose();
    }
    _logo?.dispose();
    _songImages.clear();
    _absoluteImages.clear();
  }
}

/// One image that is loading or loaded. [previous], the image of the same
/// file before a save, is shown while this one loads and freed once it has.
final class _Entry {
  _Entry(this.future, {this.hash, this._previous}) {
    unawaited(
      future.then((image) {
        _previous?.dispose();
        _previous = null;
        if (_isDisposed) {
          image?.dispose();
          return;
        }
        _image = image;
      }),
    );
  }

  final Future<ui.Image?> future;

  /// [Song.hash] of the song when the file was read.
  final String? hash;

  _Entry? _previous;
  ui.Image? _image;
  bool _isDisposed = false;

  ui.Image? get image => _image ?? _previous?.image;

  void dispose() {
    _isDisposed = true;
    _image?.dispose();
    _image = null;
    _previous?.dispose();
    _previous = null;
  }
}
