import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/song_library.dart";
import "../import_panel/import_files.dart";
import "../notifications/notify.dart";
import "toxen_scope.dart";

/// Imports the songs the user drops onto the window (`WEB-02`).
///
/// Listens to [ToxenPlatform.fileDrops], which only emits on the web for
/// now, and imports the media files in each drop with the same toasts as the
/// import panel. Drops that arrive while an import runs wait for it, so two
/// imports never write to the library at once.
class FileDropHost extends StatefulWidget {
  /// Creates the host around [child].
  const FileDropHost({super.key, required this.child});

  /// The widget that fills the window.
  final Widget child;

  @override
  State<FileDropHost> createState() => _FileDropHostState();
}

/// Runs jobs one after another. A job that throws is passed to the error
/// handler and the jobs behind it still run.
class DropQueue {
  /// Creates a queue that reports a failed job to [onError].
  DropQueue(this.onError);

  /// Called with the error of each job that throws.
  final void Function(Object error) onError;

  Future<void> _running = Future.value();

  /// Runs [job] once the jobs added before it are done. The returned future
  /// completes after [job] has finished, whether or not it threw.
  Future<void> add(Future<void> Function() job) {
    return _running = _running.then((_) async {
      try {
        await job();
      } catch (error) {
        onError(error);
      }
    });
  }
}

class _FileDropHostState extends State<FileDropHost> {
  ToxenPlatform? _platform;
  StreamSubscription<List<PickedFile>>? _subscription;
  final _queue = DropQueue(
    (error) => Notify.error("Couldn't import the dropped files: $error"),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final platform = ToxenScope.of(context).platform;
    if (identical(platform, _platform)) return;
    _platform = platform;
    unawaited(_subscription?.cancel());
    _subscription = platform.fileDrops.listen(_onDrop);
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  void _onDrop(List<PickedFile> files) {
    if (SongLibrary.isReadOnly) {
      Notify.warn(
        "The library is read-only until the Toxen3 import is applied or "
        "skipped, so songs can't be added yet.",
      );
      return;
    }
    _queue.add(() => importPickedFiles(files, skipUnsupported: true));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
