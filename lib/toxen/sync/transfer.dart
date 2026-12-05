/// Moving song files between a [SyncableSongStorage] and the server, with
/// progress (Toxen3 `Transfer.ts`). Files are streamed both ways and never
/// held in memory whole: uploads read through `openRead`, downloads go
/// through `writeVerified`, which checks the sha256 before the file
/// replaces anything.
library;

import "../server/server_transport.dart";
import "../song.dart";
import "../storage/syncable_song_storage.dart";
import "merge_types.dart";
import "sync_api.dart";
import "sync_engine_types.dart";
import "sync_v2.dart";

/// Upload and download of one file.
abstract final class Transfer {
  /// Shortest time between two progress reports of one transfer.
  static const progressInterval = Duration(milliseconds: 200);

  /// Uploads [upload] of [song] from [storage], retrying once when the
  /// server says the bytes don't match the hash (the file changed while it
  /// was read).
  ///
  /// Returns the server's answer or its refusal ([QuotaRefusal],
  /// [HashMismatchRefusal]). Throws a `ServerException` for network and
  /// server errors, and a `SongStorageException` when the file can't be
  /// read.
  static Future<SyncResult<BlobPutResponse>> uploadBlob(
    SyncApi api,
    SyncableSongStorage storage,
    Song song,
    PlannedUpload upload, {
    void Function(TransferProgress progress)? onProgress,
    Future<void>? abort,
    DateTime Function() clock = DateTime.now,
  }) async {
    final report = _Throttle(onProgress, clock);
    late SyncResult<BlobPutResponse> result;
    for (var attempt = 0; attempt < 2; attempt++) {
      final file = await storage.openRead(song, upload.localPath);
      var transferred = 0;
      final body = ServerStreamBody(
        () => file.open().map((chunk) {
          transferred += chunk.length;
          report(
            TransferProgress(
              uid: song.uid,
              path: upload.localPath,
              direction: TransferDirection.up,
              transferred: transferred,
              total: file.length,
            ),
          );
          return chunk;
        }),
        length: file.length,
      );
      result = await api.putBlob(upload.sha256, body, abort: abort);
      if (result case SyncRefused(refusal: HashMismatchRefusal())) continue;
      break;
    }
    report.flush();
    return result;
  }

  /// Downloads [relPath] of the track [uid] into [song] in [storage],
  /// checked against [sha256]. [size] is the expected length, for progress.
  ///
  /// Throws a `ServerException` for network and server errors (a 404 or
  /// 409 means the path has other content by now), and a
  /// `SongStorageException` when the bytes don't hash to [sha256] or can't
  /// be written.
  static Future<void> downloadFile(
    SyncApi api,
    SyncableSongStorage storage,
    Song song, {
    required String uid,
    required String relPath,
    required String sha256,
    required int size,
    void Function(TransferProgress progress)? onProgress,
    Future<void>? abort,
    DateTime Function() clock = DateTime.now,
  }) async {
    final report = _Throttle(onProgress, clock);
    try {
      final response = await api.openTrackFile(uid, relPath, abort: abort);
      var transferred = 0;
      final data = response.body.map((chunk) {
        transferred += chunk.length;
        report(
          TransferProgress(
            uid: uid,
            path: relPath,
            direction: TransferDirection.down,
            transferred: transferred,
            total: size,
          ),
        );
        return chunk;
      });
      await storage.writeVerified(song, relPath, data, sha256: sha256);
    } finally {
      report.flush();
    }
  }
}

/// At most one report per [Transfer.progressInterval]; [flush] delivers the
/// last held-back one.
final class _Throttle {
  _Throttle(this._onProgress, this._clock);

  final void Function(TransferProgress progress)? _onProgress;
  final DateTime Function() _clock;
  DateTime? _last;
  TransferProgress? _pending;

  void call(TransferProgress progress) {
    final onProgress = _onProgress;
    if (onProgress == null) return;
    final now = _clock();
    final last = _last;
    if (last == null || now.difference(last) >= Transfer.progressInterval) {
      _last = now;
      _pending = null;
      onProgress(progress);
    } else {
      _pending = progress;
    }
  }

  void flush() {
    final pending = _pending;
    _pending = null;
    if (pending != null) _onProgress?.call(pending);
  }
}
