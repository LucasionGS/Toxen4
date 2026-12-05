import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../toxen/platform/folder_access.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/toxen_exception.dart";

/// Small decoded copies of song backgrounds for the song rows (`PERF-04`,
/// Toxen3 `ImageCache.ts`).
///
/// A thumbnail is the background's [PreviewSize.rowThumbnail] preview
/// ([SongStorage.readPreview]) decoded to at least 160x90 (`targetWidth`
/// decoding, so a 4K background never sits in memory at full size). Decoded
/// thumbnails live in Flutter's image cache. Their PNGs are kept in
/// `cache/thumbnails/<uid>-<key>.png` in the app data folder (P-13):
///
/// - always when the storage gives a [SongStorage.previewKey] (cloud songs,
///   keyed by the manifest's sha256), because making one again costs a
///   download of the full background;
/// - for other storages only with the `enableThumbnailCache` setting on,
///   where `<key>` hashes the file's size and modified time.
///
/// A changed background gets a new key, and writing it deletes the song's
/// older files. Which files each song has is listed from the folder once, at
/// the first write, and kept current from then on. The folder is safe to
/// delete.
///
/// A thumbnail that can't be made (offline, a failed download) leaves its
/// row without one, quietly. It is tried again when a row asks for it after
/// [retryDelay], which doubles with each failure up to [maxRetryDelay].
final class ThumbnailCache {
  ThumbnailCache._(this._appData, this._clock);

  /// A cache of its own over [appData], not the shared one, with [clock]
  /// for the retry delays.
  @visibleForTesting
  ThumbnailCache.standalone(FolderAccess appData, {DateTime Function()? clock})
    : this._(appData, clock ?? DateTime.now);

  static ThumbnailCache? _shared;

  /// The cache that stores its files in [appData]. Every caller with the same
  /// folder gets the same instance.
  factory ThumbnailCache.of(FolderAccess appData) {
    final shared = _shared;
    if (shared != null && identical(shared._appData, appData)) return shared;
    return _shared = ThumbnailCache._(appData, DateTime.now);
  }

  /// The preview a thumbnail is made from.
  static const size = PreviewSize.rowThumbnail;

  /// Folder inside the app data folder.
  static const folder = "cache/thumbnails";

  /// How long a thumbnail that couldn't be made isn't tried again.
  static const retryDelay = Duration(seconds: 30);

  /// Longest [retryDelay] after repeated failures.
  static const maxRetryDelay = Duration(minutes: 10);

  final FolderAccess _appData;
  final DateTime Function() _clock;
  final _generations = <String, int>{};
  final _stamps = <String, Future<String?>>{};
  // Keyed by [_failureKey], not by the provider, which holds the song and
  // its storage and would keep a logged-out cloud storage alive
  final _failures = <String, _Failure>{};
  DateTime? _nextPrune;
  Future<Map<String, Set<String>>>? _index;

  /// The thumbnail image of [song]'s background, or `null` when the song has
  /// no background or no library is loaded. [storage] defaults to the storage
  /// that loaded the song, so a cloud-only song's row reads its background
  /// from the cloud, as the full-screen background does.
  ImageProvider? thumbnail(Song song, {SongStorage? storage}) {
    final relPath = song.paths.background;
    final source = storage ?? song.storage ?? SongLibrary.storage;
    if (relPath == null || relPath.isEmpty || source == null) return null;
    return ThumbnailImage._(
      this,
      source,
      song,
      relPath,
      source.previewKey(song, relPath),
      _generations[song.uid] ?? 0,
    );
  }

  /// Forgets what is known about [song]'s background. Call it after the
  /// background file was replaced; later [thumbnail] providers read the new
  /// file.
  void invalidate(Song song) {
    _generations[song.uid] = (_generations[song.uid] ?? 0) + 1;
    _stamps.removeWhere((key, _) => key.startsWith("${song.uid}|"));
    _failures.removeWhere((key, _) => key.startsWith("${song.uid}|"));
  }

  //#region Loading

  /// The thumbnail of [key], or throws when it can't be made. Failures are
  /// remembered, and until their retry time the same error is thrown again
  /// without reading anything. A [PreviewDroppedException] isn't a failure.
  Future<ui.Image> _load(
    ThumbnailImage key,
    ImageDecoderCallback decode,
    bool Function() isWanted,
  ) async {
    final failureKey = _failureKey(key);
    final failure = _failures[failureKey];
    if (failure != null && _clock().isBefore(failure.retryAt)) {
      throw failure.error;
    }
    try {
      final image = await _make(key, decode, isWanted);
      _failures.remove(failureKey);
      return image;
    } on PreviewDroppedException {
      rethrow;
    } catch (error) {
      final now = _clock();
      _pruneFailures(now);
      final count = (failure?.count ?? 0) + 1;
      // The exponent stops growing long before it could overflow
      final delay = retryDelay * pow(2, min(count, 16) - 1);
      _failures[failureKey] = _Failure(
        error,
        count,
        now.add(delay > maxRetryDelay ? maxRetryDelay : delay),
      );
      rethrow;
    }
  }

  /// `<uid>|<storage>|<relPath>|<previewKey>`. The storage is told apart by
  /// its identity hash, so a new storage (after a logout) tries at once, as
  /// a new provider does.
  static String _failureKey(ThumbnailImage key) =>
      "${key.song.uid}|${identityHashCode(key.storage)}|${key.relPath}|"
      "${key.previewKey ?? ""}";

  /// Forgets failures whose retry time passed more than [maxRetryDelay] ago,
  /// at most once per [maxRetryDelay]. Nobody asked for those again, and
  /// keys of storages that are gone or of replaced backgrounds would pile up
  /// otherwise.
  void _pruneFailures(DateTime now) {
    final next = _nextPrune;
    if (next != null && now.isBefore(next)) return;
    _nextPrune = now.add(maxRetryDelay);
    final expired = now.subtract(maxRetryDelay);
    _failures.removeWhere((_, failure) => failure.retryAt.isBefore(expired));
  }

  /// How many failures are remembered.
  @visibleForTesting
  int get failureCount => _failures.length;

  Future<ui.Image> _make(
    ThumbnailImage key,
    ImageDecoderCallback decode,
    bool Function() isWanted,
  ) async {
    final contentKey = key.previewKey;
    final String? fileName;
    if (contentKey != null) {
      fileName = _fileName(key.song, contentKey);
    } else if (Settings.get(SettingKeys.enableThumbnailCache)) {
      fileName = await _diskName(key);
    } else {
      fileName = null;
    }

    if (fileName != null) {
      final cached = await _readDisk(fileName);
      if (cached != null) {
        try {
          final buffer = await ui.ImmutableBuffer.fromUint8List(cached);
          return await _firstFrame(await decode(buffer));
        } on Exception catch (error) {
          debugPrint("Thumbnail $fileName is unreadable, rebuilding: $error");
        }
      }
    }

    final image = await _decodePreview(key, decode, isWanted);
    if (fileName != null) await _store(image, fileName);
    return image;
  }

  /// Reads the preview and decodes it at thumbnail size. The encoded bytes,
  /// several MB for a full background, are referenced only in here, so they
  /// can be freed as soon as the decoder has its copy.
  Future<ui.Image> _decodePreview(
    ThumbnailImage key,
    ImageDecoderCallback decode,
    bool Function() isWanted,
  ) async {
    final bytes = await key.storage.readPreview(
      key.song,
      key.relPath,
      size,
      isWanted: isWanted,
    );
    if (bytes == null) {
      throw SongStorageException(
        "The background ${key.relPath} of \"${key.song.displayName}\" "
        "doesn't exist. Pick another file in Edit Song.",
      );
    }
    final codec = await decode(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: _targetSize,
    );
    return _firstFrame(codec);
  }

  static Future<ui.Image> _firstFrame(ui.Codec codec) async {
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// Writes [image] as a PNG in the background. A thumbnail that can't be
  /// kept is still shown.
  Future<void> _store(ui.Image image, String fileName) async {
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) return;
      final bytes = png.buffer.asUint8List(
        png.offsetInBytes,
        png.lengthInBytes,
      );
      unawaited(_writeDisk(fileName, bytes));
    } on Exception catch (error) {
      debugPrint("Thumbnail $fileName couldn't be cached: $error");
    }
  }

  /// Decodes to the smallest size that still covers 160x90, never larger
  /// than the source.
  static ui.TargetImageSize _targetSize(int sourceWidth, int sourceHeight) {
    final scale = max(size.width / sourceWidth, size.height / sourceHeight);
    if (scale >= 1) return ui.TargetImageSize(width: sourceWidth);
    return ui.TargetImageSize(width: (sourceWidth * scale).ceil());
  }

  //#endregion

  //#region Disk

  /// `<uid>-<key>.png`, with anything but letters, digits and `_` in the key
  /// replaced, so the last `-` separates the uid from the key ([_songOf]).
  static String _fileName(Song song, String key) {
    final unsafe = RegExp(r"[^A-Za-z0-9_]");
    final uid = song.uid.replaceAll(RegExp(r"[^A-Za-z0-9_-]"), "_");
    return "$uid-${key.replaceAll(unsafe, "_")}.png";
  }

  Future<String?> _diskName(ThumbnailImage key) async {
    final stampKey = "${key.song.uid}|${key.relPath}|${key.generation}";
    final stamp = await (_stamps[stampKey] ??= _stampOf(key));
    if (stamp == null) return null;
    return _fileName(key.song, stamp);
  }

  /// A hash of the source file's name, size and modified time.
  Future<String?> _stampOf(ThumbnailImage key) async {
    try {
      final files = await key.storage.list(key.song);
      final entry = files.where((file) => file.relPath == key.relPath);
      if (entry.isEmpty) return null;
      final file = entry.first;
      return _fnv1a(
        "${file.relPath}|${file.sizeBytes}|"
        "${file.modified.millisecondsSinceEpoch}",
      ).toRadixString(16);
    } on ToxenException {
      return null;
    }
  }

  Future<Uint8List?> _readDisk(String fileName) async {
    try {
      return await _appData.readBytes("$folder/$fileName");
    } on ToxenException {
      return null;
    }
  }

  /// Writes [fileName] and deletes the other `<uid>-<key>.png` files of its
  /// song, which belong to backgrounds it no longer has. Other songs' files
  /// are never touched.
  Future<void> _writeDisk(String fileName, Uint8List bytes) async {
    try {
      await _appData.writeBytes("$folder/$fileName", bytes);
      final index = await _diskIndex();
      final song = _songOf(fileName)!;
      final stale = [
        for (final name in index[song] ?? const <String>{})
          if (name != fileName) name,
      ];
      index[song] = {fileName};
      for (final name in stale) {
        try {
          await _appData.delete("$folder/$name");
        } on ToxenException {
          // Still there: the song's next write tries again
          (index[song] ??= {}).add(name);
          rethrow;
        }
      }
    } on ToxenException catch (error) {
      debugPrint("Thumbnail $fileName couldn't be cached: ${error.message}");
    }
  }

  /// The kept files of each song, by the uid part of their names ([_songOf]).
  /// The folder is listed once, at the first write, instead of at every
  /// write: on web each entry of a listing is an async step, and a first
  /// scroll through thousands of cloud songs writes thousands of files. A
  /// failed listing is tried again at the next write.
  Future<Map<String, Set<String>>> _diskIndex() async {
    final pending = _index ??= _listIndex();
    try {
      return await pending;
    } on ToxenException {
      if (identical(_index, pending)) _index = null;
      rethrow;
    }
  }

  Future<Map<String, Set<String>>> _listIndex() async {
    final index = <String, Set<String>>{};
    for (final entry in await _appData.list(folder)) {
      if (entry.isDirectory) continue;
      final song = _songOf(entry.name);
      if (song != null) (index[song] ??= {}).add(entry.name);
    }
    return index;
  }

  /// The uid part of a `<uid>-<key>.png` name, or `null` for anything else.
  /// A key has no `-`, so `abc-def-1111.png` belongs to `abc-def`, not `abc`.
  static String? _songOf(String name) {
    if (!name.endsWith(".png")) return null;
    final dash = name.lastIndexOf("-");
    return dash > 0 ? name.substring(0, dash) : null;
  }

  static int _fnv1a(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  //#endregion
}

/// A thumbnail that couldn't be made: the error, how many times in a row,
/// and when it may be tried again.
final class _Failure {
  _Failure(this.error, this.count, this.retryAt);

  final Object error;
  final int count;
  final DateTime retryAt;
}

/// The [ImageProvider] returned by [ThumbnailCache.thumbnail].
@immutable
class ThumbnailImage extends ImageProvider<ThumbnailImage> {
  const ThumbnailImage._(
    this._cache,
    this.storage,
    this.song,
    this.relPath,
    this.previewKey,
    this.generation,
  );

  final ThumbnailCache _cache;

  /// Where the song's files live.
  final SongStorage storage;

  /// The song whose background this is.
  final Song song;

  /// The background's path relative to the song folder.
  final String relPath;

  /// The storage's [SongStorage.previewKey] of the background when the
  /// provider was made (a cloud manifest's sha256), so a background changed
  /// by a sync is a new image. `null` for local storages.
  final String? previewKey;

  /// Bumped by [ThumbnailCache.invalidate].
  final int generation;

  @override
  Future<ThumbnailImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    ThumbnailImage key,
    ImageDecoderCallback decode,
  ) {
    return _ThumbnailCompleter(
      key,
      (isWanted) => _cache._load(key, decode, isWanted),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThumbnailImage &&
      identical(other.storage, storage) &&
      other.song.uid == song.uid &&
      other.relPath == relPath &&
      other.previewKey == previewKey &&
      other.generation == generation;

  @override
  int get hashCode => Object.hash(
    identityHashCode(storage),
    song.uid,
    relPath,
    previewKey,
    generation,
  );
}

/// Shows one thumbnail and tells the loader whether anyone still wants it.
///
/// The image cache adds the first listener to a new completer (it listens
/// to every pending image), and rows listen after it. Once a row has
/// listened and every listener but that first one is gone, the row scrolled
/// away: [isWanted] turns false, and a download still waiting in the queue
/// is dropped. The thumbnail is then evicted from the image cache, so a row
/// that comes back starts a fresh load. Failures are reported silently; the
/// row shows no thumbnail ([Image.errorBuilder]).
final class _ThumbnailCompleter extends ImageStreamCompleter {
  _ThumbnailCompleter(
    this._key,
    Future<ui.Image> Function(bool Function() isWanted) load,
  ) {
    _loading[_key] = this;
    unawaited(load(isWanted).then(_loaded, onError: _failed));
  }

  // The newest completer still loading for each key. After the image cache
  // is cleared (memory pressure on a phone), a new completer for the same
  // key can be pending while the old one is still loading; only the newest
  // one may evict the key, or the old one's failure would evict the new one.
  static final _loading = <ThumbnailImage, _ThumbnailCompleter>{};

  final ThumbnailImage _key;
  final _listening = <ImageStreamListener>[];
  ImageStreamListener? _first;
  var _hadOthers = false;

  /// Whether a listener other than the image cache's is attached, or none
  /// has come yet.
  bool isWanted() {
    // Still being handed to the image cache
    if (_first == null) return true;
    if (_listening.isEmpty) return false;
    if (!_hadOthers) return true;
    return _listening.any((listener) => !identical(listener, _first));
  }

  @override
  void addListener(ImageStreamListener listener) {
    if (_first == null) {
      _first = listener;
    } else {
      _hadOthers = true;
    }
    _listening.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(ImageStreamListener listener) {
    _listening.remove(listener);
    super.removeListener(listener);
  }

  void _loaded(ui.Image image) {
    if (identical(_loading[_key], this)) _loading.remove(_key);
    // Evicted while loading and nobody listens: the completer may be disposed
    if (!hasListeners) {
      image.dispose();
      return;
    }
    setImage(ImageInfo(image: image, debugLabel: "thumbnail ${_key.song.uid}"));
  }

  void _failed(Object error, StackTrace stack) {
    if (error is! PreviewDroppedException && hasListeners) {
      reportError(
        context: ErrorDescription("loading the thumbnail of ${_key.relPath}"),
        exception: error,
        stack: stack,
        silent: true,
      );
    }
    // Not cached, so the next row that asks loads again (after the retry
    // delay of a failure)
    if (identical(_loading[_key], this)) {
      _loading.remove(_key);
      PaintingBinding.instance.imageCache.evict(_key);
    }
  }
}
