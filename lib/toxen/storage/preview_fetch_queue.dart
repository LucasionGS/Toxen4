import "dart:async";
import "dart:collection";
import "dart:math";

import "song_storage.dart";

/// Runs preview downloads a few at a time, newest first.
///
/// Song rows ask for their thumbnails as they scroll into view, so the
/// newest request belongs to a row on screen and the oldest to one that may
/// have scrolled past: waiting requests start last-in first-out. A waiting
/// request whose `isWanted` says no when its turn comes is dropped with a
/// [PreviewDroppedException] and never downloaded. [limit] is read each time
/// a slot frees, so a storage can lower it while playback downloads run.
final class PreviewFetchQueue {
  /// Creates a queue that runs at most [limit] requests at once (at least
  /// one).
  PreviewFetchQueue({required this.limit});

  /// How many requests may run at once, read whenever a slot frees.
  final int Function() limit;
  final _waiting = ListQueue<_Job<Object?>>();
  var _running = 0;

  /// Requests downloading now.
  int get running => _running;

  /// Requests waiting for a slot.
  int get waiting => _waiting.length;

  /// Runs [fetch] once a slot is free and returns its result. [relPath]
  /// names the file in a [PreviewDroppedException].
  Future<T> run<T>(
    String relPath,
    Future<T> Function() fetch, {
    bool Function()? isWanted,
  }) {
    final job = _Job<T>(relPath, fetch, isWanted);
    _waiting.addLast(job);
    pump();
    return job.result.future;
  }

  /// Starts waiting requests while slots are free. Call it when [limit] may
  /// have risen.
  void pump() {
    while (_waiting.isNotEmpty && _running < max(1, limit())) {
      final job = _waiting.removeLast();
      if (job.isWanted?.call() == false) {
        job.result.completeError(PreviewDroppedException(job.relPath));
        continue;
      }
      _running++;
      unawaited(_start(job));
    }
  }

  Future<void> _start<T>(_Job<T> job) async {
    try {
      job.result.complete(await job.fetch());
    } catch (error, stack) {
      job.result.completeError(error, stack);
    } finally {
      _running--;
      pump();
    }
  }
}

final class _Job<T> {
  _Job(this.relPath, this.fetch, this.isWanted);

  final String relPath;
  final Future<T> Function() fetch;
  final bool Function()? isWanted;
  final result = Completer<T>();
}
