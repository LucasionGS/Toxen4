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
import "../../toxen/theme/image_palette.dart";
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

  /// Loads [source] and returns a picture the caller owns and disposes, or
  /// null when it can't be read or decoded. An animated GIF or WebP plays its
  /// frames while the picture is listened to. A video background is null
  /// without being read: the video layer plays it (`BG-08`), and the next
  /// candidate shows underneath.
  Future<BackgroundImage?> loadBackground(BackgroundSource source) async {
    if (isVideoBackground(source)) return null;
    switch (source) {
      case SongBackgroundSource(:final song, :final relPath):
        final entry = _songEntry(song, relPath);
        await entry.future;
        if (entry.isAnimated) {
          // The cache holds the first frame only; play the file itself
          return _decodeBackground(() async {
            final storage = song.storage;
            return storage?.readBytes(song, relPath);
          });
        }
        // Null when the entry was dropped while loading
        final image = entry.image?.clone();
        return image == null ? null : BackgroundImage.still(image);
      case PlaylistBackgroundSource():
        final library = SongLibrary.storage?.libraryPath;
        if (library == null) return null;
        return _decodeBackground(
          () => _folder(library).readBytes(source.relPath),
        );
      case DefaultBackgroundSource(:final location):
        if (source.isUrl) return null;
        return _decodeBackground(() => _readAbsolute(location));
      case ThemeBackgroundSource(:final theme, :final relPath):
        return _decodeBackground(() => Themes.readImage(theme, relPath));
      case BuiltInBackgroundSource():
        final image = await _decodeAsset(BuiltInBackgroundSource.asset);
        return image == null ? null : BackgroundImage.still(image.image);
    }
  }

  /// A copy of [source]'s first frame of at most [ImagePalette.sampleSize] px
  /// on its long edge, as straight RGBA, for [ImagePalette.fromRgba]. Null
  /// for a video, a URL, or a file that can't be read or decoded. Nothing is
  /// kept: the image isn't added to the caches of [songImage] and
  /// [loadBackground].
  Future<ImageSample?> loadSample(BackgroundSource source) async {
    if (isVideoBackground(source)) return null;
    final Future<Uint8List?> Function() read;
    switch (source) {
      case SongBackgroundSource(:final song, :final relPath):
        read = () async => song.storage?.readBytes(song, relPath);
      case PlaylistBackgroundSource():
        final library = SongLibrary.storage?.libraryPath;
        if (library == null) return null;
        read = () => _folder(library).readBytes(source.relPath);
      case DefaultBackgroundSource(:final location):
        if (source.isUrl) return null;
        read = () => _readAbsolute(location);
      case ThemeBackgroundSource(:final theme, :final relPath):
        read = () => Themes.readImage(theme, relPath);
      case BuiltInBackgroundSource():
        read = () async {
          final data = await rootBundle.load(BuiltInBackgroundSource.asset);
          return data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        };
    }
    final codec = await _openCodec(read, getTargetSize: _sampleSize);
    if (codec == null) return null;
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final data = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        if (data == null || _isDisposed) return null;
        return (
          rgba: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          width: image.width,
          height: image.height,
        );
      } finally {
        image.dispose();
      }
    } on Exception {
      return null;
    } finally {
      codec.dispose();
    }
  }

  static ui.TargetImageSize _sampleSize(int width, int height) {
    const limit = ImagePalette.sampleSize;
    if (width <= limit && height <= limit) return ui.TargetImageSize();
    return width >= height
        ? ui.TargetImageSize(width: limit)
        : ui.TargetImageSize(height: limit);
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

  Future<_Decoded?> _decodeAsset(String asset) => _decodeBytes(() async {
    final data = await rootBundle.load(asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  });

  /// Reads and decodes the first frame; a missing, unreadable or
  /// undecodable file is null.
  Future<_Decoded?> _decodeBytes(Future<Uint8List?> Function() read) async {
    final codec = await _openCodec(read);
    if (codec == null) return null;
    try {
      final frame = await codec.getNextFrame();
      if (_isDisposed) {
        frame.image.dispose();
        return null;
      }
      return (image: frame.image, frameCount: codec.frameCount);
    } on Exception {
      return null;
    } finally {
      codec.dispose();
    }
  }

  /// Reads and decodes a background, keeping the codec of an animated one.
  Future<BackgroundImage?> _decodeBackground(
    Future<Uint8List?> Function() read,
  ) async {
    final codec = await _openCodec(read);
    if (codec == null) return null;
    try {
      final frame = await codec.getNextFrame();
      if (_isDisposed) {
        frame.image.dispose();
        codec.dispose();
        return null;
      }
      if (codec.frameCount > 1) return BackgroundImage._animated(codec, frame);
      codec.dispose();
      return BackgroundImage.still(frame.image);
    } on Exception {
      codec.dispose();
      return null;
    }
  }

  Future<ui.Codec?> _openCodec(
    Future<Uint8List?> Function() read, {
    ui.TargetImageSizeCallback getTargetSize = _targetSize,
  }) async {
    try {
      final bytes = await read();
      if (bytes == null || bytes.isEmpty || _isDisposed) return null;
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      return await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: getTargetSize,
      );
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

/// A small copy of an image as straight RGBA bytes, `width * height`
/// pixels, for [ImagePalette.fromRgba].
typedef ImageSample = ({Uint8List rgba, int width, int height});

/// The first frame of a file and how many frames it has.
typedef _Decoded = ({ui.Image image, int frameCount});

/// One image that is loading or loaded. [previous], the image of the same
/// file before a save, is shown while this one loads and freed once it has.
final class _Entry {
  _Entry(this.future, {this.hash, this._previous}) {
    unawaited(
      future.then((decoded) {
        _previous?.dispose();
        _previous = null;
        if (_isDisposed) {
          decoded?.image.dispose();
          return;
        }
        _image = decoded?.image;
        isAnimated = (decoded?.frameCount ?? 1) > 1;
      }),
    );
  }

  final Future<_Decoded?> future;

  /// Whether the file has more than one frame (an animated GIF or WebP).
  bool isAnimated = false;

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

/// A decoded background the caller owns: a still image, or an animated GIF
/// or WebP that steps through its frames while anything listens. Listeners
/// hear each new frame; [image] is always the frame to draw.
final class BackgroundImage extends ChangeNotifier {
  /// A background of one frame.
  BackgroundImage.still(ui.Image image) : _image = image, _codec = null;

  BackgroundImage._animated(ui.Codec codec, ui.FrameInfo first)
    : _codec = codec,
      _image = first.image,
      _duration = first.duration;

  final ui.Codec? _codec;
  ui.Image _image;
  Duration _duration = Duration.zero;
  Timer? _timer;
  int _shown = 1; // Frames shown, the first included
  bool _isDecoding = false;
  bool _isDisposed = false;

  /// The frame to draw now.
  ui.Image get image => _image;

  /// Whether the background has more than one frame.
  bool get isAnimated => _codec != null;

  @override
  void addListener(VoidCallback listener) {
    final wasIdle = !hasListeners;
    super.addListener(listener);
    if (wasIdle) _schedule();
  }

  @override
  void removeListener(VoidCallback listener) {
    // A painter lets go after the picture it drew was disposed
    if (_isDisposed) return;
    super.removeListener(listener);
    if (hasListeners) return;
    _timer?.cancel();
    _timer = null;
  }

  void _schedule() {
    final codec = _codec;
    if (codec == null || _isDisposed || _timer != null || _isDecoding) return;
    if (!hasListeners || _isFinished(codec)) return;
    // A frame of 0 ms (common in GIFs) is shown for 100 ms, as browsers do
    final wait = _duration > const Duration(milliseconds: 10)
        ? _duration
        : const Duration(milliseconds: 100);
    _timer = Timer(wait, () {
      _timer = null;
      unawaited(_advance(codec));
    });
  }

  /// Whether the last loop of a GIF that doesn't repeat forever has played.
  bool _isFinished(ui.Codec codec) {
    final repeats = codec.repetitionCount;
    if (repeats < 0) return false; // Forever
    return _shown >= codec.frameCount * (repeats + 1);
  }

  Future<void> _advance(ui.Codec codec) async {
    _isDecoding = true;
    try {
      final frame = await codec.getNextFrame();
      if (_isDisposed) {
        frame.image.dispose();
        return;
      }
      _image.dispose();
      _image = frame.image;
      _duration = frame.duration;
      _shown++;
      notifyListeners();
    } on Exception {
      return; // Keep the last frame
    } finally {
      _isDecoding = false;
    }
    _schedule();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
    _timer = null;
    _codec?.dispose();
    _image.dispose();
    super.dispose();
  }
}
