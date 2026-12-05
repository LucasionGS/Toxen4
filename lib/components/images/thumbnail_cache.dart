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
/// A thumbnail is the background decoded to at least 160x90 (`targetWidth`
/// decoding, so a 4K background never sits in memory at full size). Decoded
/// thumbnails live in Flutter's image cache. With the `enableThumbnailCache`
/// setting on (P-13), the PNG of each thumbnail is also written to
/// `cache/thumbnails/<uid>-<hash>.png` in the app data folder, where `<hash>`
/// follows the source file's size and modified time, so a changed background
/// is regenerated. The folder is safe to delete.
final class ThumbnailCache {
  ThumbnailCache._(this._appData);

  static ThumbnailCache? _shared;

  /// The cache that stores its files in [appData]. Every caller with the same
  /// folder gets the same instance.
  factory ThumbnailCache.of(FolderAccess appData) {
    final shared = _shared;
    if (shared != null && identical(shared._appData, appData)) return shared;
    return _shared = ThumbnailCache._(appData);
  }

  /// Thumbnail width in pixels.
  static const width = 160;

  /// Thumbnail height in pixels.
  static const height = 90;

  /// Folder inside the app data folder.
  static const folder = "cache/thumbnails";

  final FolderAccess _appData;
  final _generations = <String, int>{};
  final _stamps = <String, Future<String?>>{};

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
      _generations[song.uid] ?? 0,
    );
  }

  /// Forgets what is known about [song]'s background. Call it after the
  /// background file was replaced; later [thumbnail] providers read the new
  /// file.
  void invalidate(Song song) {
    _generations[song.uid] = (_generations[song.uid] ?? 0) + 1;
    _stamps.removeWhere((key, _) => key.startsWith("${song.uid}|"));
  }

  //#region Loading

  Future<ui.Codec> _load(
    ThumbnailImage key,
    ImageDecoderCallback decode,
  ) async {
    final useDisk = Settings.get(SettingKeys.enableThumbnailCache);
    final fileName = useDisk ? await _diskName(key) : null;

    if (fileName != null) {
      final cached = await _readDisk(fileName);
      if (cached != null) {
        try {
          return await decode(await ui.ImmutableBuffer.fromUint8List(cached));
        } on Exception catch (error) {
          debugPrint("Thumbnail $fileName is unreadable, rebuilding: $error");
        }
      }
    }

    final bytes = await key.storage.readBytes(key.song, key.relPath);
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
    if (fileName == null) return codec;
    try {
      final stored = await _storeAndReload(codec, fileName, decode);
      // The stored PNG replaces it
      codec.dispose();
      return stored;
    } on Exception catch (error) {
      debugPrint("Thumbnail $fileName couldn't be cached: $error");
      return codec;
    }
  }

  /// Writes the first frame of [codec] as a PNG and decodes that PNG, so the
  /// image shown is the one the next run reads.
  Future<ui.Codec> _storeAndReload(
    ui.Codec codec,
    String fileName,
    ImageDecoderCallback decode,
  ) async {
    final frame = await codec.getNextFrame();
    final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    if (png == null) throw Exception("The thumbnail has no PNG form.");
    final bytes = png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    unawaited(_writeDisk(fileName, bytes));
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  /// Decodes to the smallest size that still covers 160x90, never larger
  /// than the source.
  static ui.TargetImageSize _targetSize(int sourceWidth, int sourceHeight) {
    final scale = max(width / sourceWidth, height / sourceHeight);
    if (scale >= 1) return ui.TargetImageSize(width: sourceWidth);
    return ui.TargetImageSize(width: (sourceWidth * scale).ceil());
  }

  //#endregion

  //#region Disk

  Future<String?> _diskName(ThumbnailImage key) async {
    final stampKey = "${key.song.uid}|${key.relPath}|${key.generation}";
    final stamp = await (_stamps[stampKey] ??= _stampOf(key));
    if (stamp == null) return null;
    final uid = key.song.uid.replaceAll(RegExp(r"[^A-Za-z0-9_-]"), "_");
    return "$uid-$stamp.png";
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

  Future<void> _writeDisk(String fileName, Uint8List bytes) async {
    try {
      await _appData.writeBytes("$folder/$fileName", bytes);
      await deleteStale(_appData, fileName);
    } on ToxenException catch (error) {
      debugPrint("Thumbnail $fileName couldn't be cached: ${error.message}");
    }
  }

  /// Deletes the other `<uid>-<hash>.png` files of [fileName]'s song, which
  /// belong to backgrounds it no longer has. Only this cache's own folder is
  /// touched.
  @visibleForTesting
  static Future<void> deleteStale(FolderAccess appData, String fileName) async {
    final prefix = fileName.substring(0, fileName.lastIndexOf("-") + 1);
    for (final entry in await appData.list(folder)) {
      final name = entry.name;
      if (entry.isDirectory || name == fileName) continue;
      if (!name.startsWith(prefix) || !name.endsWith(".png")) continue;
      // A hash has no `-`, so a longer uid that starts with this one isn't it
      final hash = name.substring(prefix.length, name.length - 4);
      if (hash.contains("-")) continue;
      await appData.delete("$folder/$name");
    }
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

/// The [ImageProvider] returned by [ThumbnailCache.thumbnail].
@immutable
class ThumbnailImage extends ImageProvider<ThumbnailImage> {
  const ThumbnailImage._(
    this._cache,
    this.storage,
    this.song,
    this.relPath,
    this.generation,
  );

  final ThumbnailCache _cache;

  /// Where the song's files live.
  final SongStorage storage;

  /// The song whose background this is.
  final Song song;

  /// The background's path relative to the song folder.
  final String relPath;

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
    return MultiFrameImageStreamCompleter(
      codec: _cache._load(key, decode),
      scale: 1,
      debugLabel: "thumbnail ${song.uid}",
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThumbnailImage &&
      identical(other.storage, storage) &&
      other.song.uid == song.uid &&
      other.relPath == relPath &&
      other.generation == generation;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(storage), song.uid, relPath, generation);
}
