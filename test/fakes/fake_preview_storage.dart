import "dart:async";
import "dart:typed_data";

import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// A [SongStorage] that only serves previews, for thumbnail tests. Each
/// song's background is in [files] under `<uid>/<relPath>`; [keys] gives it
/// a [previewKey] as the cloud does (none: a local storage). Counts what it
/// was asked, can hold reads at [gate] and can be [offline].
final class FakePreviewStorage implements SongStorage {
  /// The encoded background of each song, keyed by `<uid>/<relPath>`.
  final files = <String, Uint8List>{};

  /// Preview keys, keyed like [files]. A missing key is `null`.
  final keys = <String, String>{};

  /// Every [readPreview] call, as `<uid>/<relPath>`.
  final reads = <String>[];

  /// Bytes [readPreview] returned in total.
  var bytesRead = 0;

  /// The `isWanted` of each [readPreview] call, in order.
  final wanted = <bool Function()?>[];

  /// When set, [readPreview] waits for it before answering.
  Completer<void>? gate;

  /// Whether [readPreview] throws as a storage without a network does.
  var offline = false;

  @override
  SongStorageKind get kind => SongStorageKind.cloud;

  @override
  String? previewKey(Song song, String relPath) => keys["${song.uid}/$relPath"];

  @override
  Future<Uint8List?> readPreview(
    Song song,
    String relPath,
    PreviewSize size, {
    bool Function()? isWanted,
  }) async {
    final path = "${song.uid}/$relPath";
    reads.add(path);
    wanted.add(isWanted);
    await gate?.future;
    // As the cloud's queue does when the request's turn comes
    if (isWanted?.call() == false) throw PreviewDroppedException(relPath);
    if (offline) {
      throw SongStorageException(
        "Couldn't download \"$relPath\" from the cloud: offline.",
      );
    }
    final bytes = files[path];
    bytesRead += bytes?.length ?? 0;
    return bytes;
  }

  @override
  Future<List<SongFileEntry>> list(Song song) async => [
    for (final entry in files.entries)
      if (entry.key.startsWith("${song.uid}/"))
        SongFileEntry(
          relPath: entry.key.substring(song.uid.length + 1),
          sizeBytes: entry.value.length,
          modified: DateTime.utc(2026),
        ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError("${invocation.memberName} isn't faked.");
}
