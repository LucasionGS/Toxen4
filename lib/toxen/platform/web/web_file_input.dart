import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";

import "package:web/web.dart" as web;

import "../../toxen_exception.dart";
import "../toxen_platform.dart";
import "opfs_blob.dart";

/// File and folder picking plus window drag-and-drop for the web build
/// (`WEB-02`).
///
/// Files are never read up front: each [PickedFile] keeps the browser's
/// `File`, which an import streams into OPFS ([BlobPickedFile]) and
/// [PickedFile.readBytes] reads with `arrayBuffer()`, so a folder of songs
/// costs no memory until it's imported, and a big file never has to fit in
/// memory.
final class WebFileInput {
  /// Creates the input. Nothing listens until [attach].
  WebFileInput();

  final _drops = StreamController<List<PickedFile>>.broadcast();
  bool _isAttached = false;

  /// Starts listening for files dropped onto the page.
  void attach() {
    if (_isAttached) return;
    _isAttached = true;
    web.window.addEventListener("dragover", _onDragOver.toJS);
    web.window.addEventListener("drop", _onDrop.toJS);
  }

  /// One event per drop, with folders expanded recursively and each file's
  /// [PickedFile.relativePath] keeping its folders.
  Stream<List<PickedFile>> get drops => _drops.stream;

  //#region Dialogs

  /// Opens the browser's file dialog filtered to [kind].
  Future<List<PickedFile>> pickFiles({
    required PickFileKind kind,
    bool allowMultiple = false,
  }) async {
    final files = await _chooseWithInput(
      accept: _acceptOf(kind),
      allowMultiple: allowMultiple,
      isFolder: false,
    );
    return [for (final file in files) _WebPickedFile(file, file.name)];
  }

  /// Whether the browser can pick a folder (`showDirectoryPicker` or an
  /// `<input webkitdirectory>`).
  bool get canPickFolder => _hasDirectoryPicker || _hasDirectoryInput;

  /// Lets the user choose a folder and returns the files in it matching
  /// [kind], recursively. Each file's [PickedFile.relativePath] starts with
  /// the folder's name.
  Future<List<PickedFile>> pickFolder({required PickFileKind kind}) async {
    final List<PickedFile> files;
    if (_hasDirectoryPicker) {
      files = await _pickWithDirectoryPicker();
    } else if (_hasDirectoryInput) {
      final chosen = await _chooseWithInput(
        accept: null,
        allowMultiple: true,
        isFolder: true,
      );
      files = [
        for (final file in chosen)
          _WebPickedFile(
            file,
            file.webkitRelativePath.isEmpty
                ? file.name
                : file.webkitRelativePath,
          ),
      ];
    } else {
      throw const UnsupportedPlatformException(
        "This browser can't pick folders. Choose the files instead.",
      );
    }
    final extensions = kind.extensions;
    if (extensions == null) return files;
    return [
      for (final file in files)
        if (extensions.contains(_extensionOf(file.name))) file,
    ];
  }

  bool get _hasDirectoryPicker => web.window.has("showDirectoryPicker");

  bool get _hasDirectoryInput => web.HTMLInputElement().has("webkitdirectory");

  /// The `accept` attribute for [kind]: dotted extensions, plus the broad
  /// MIME types for media so phones list everything they can play.
  static String? _acceptOf(PickFileKind kind) {
    final extensions = kind.extensions;
    if (extensions == null) return null;
    return [
      for (final extension in extensions) ".$extension",
      if (kind == PickFileKind.media ||
          kind == PickFileKind.mediaAndPackages) ...[
        "audio/*",
        "video/*",
      ],
      if (kind == PickFileKind.images) "image/*",
    ].join(",");
  }

  /// Opens a hidden `<input type=file>` and resolves with what the user
  /// chose, or with an empty list on cancel.
  Future<List<web.File>> _chooseWithInput({
    required String? accept,
    required bool allowMultiple,
    required bool isFolder,
  }) {
    final completer = Completer<List<web.File>>();
    final input = web.HTMLInputElement()
      ..type = "file"
      ..multiple = allowMultiple
      ..style.display = "none";
    if (accept != null) input.accept = accept;
    if (isFolder) input.webkitdirectory = true;

    Timer? fallback;
    late final JSFunction onFocus;

    List<web.File> chosen() {
      final list = input.files;
      return [
        if (list != null)
          for (var i = 0; i < list.length; i++) list.item(i)!,
      ];
    }

    void finish(List<web.File> files) {
      fallback?.cancel();
      web.window.removeEventListener("focus", onFocus);
      input.remove();
      if (!completer.isCompleted) completer.complete(files);
    }

    onFocus = ((web.Event _) {
      // Browsers without the input's `cancel` event (Safari before 16.4)
      // only give focus back when the dialog is dismissed. `change` can
      // follow focus a little later, and much later for a big folder.
      fallback?.cancel();
      fallback = Timer(
        isFolder ? _folderCancelFallback : _fileCancelFallback,
        () => finish(chosen()),
      );
    }).toJS;

    input.addEventListener("change", ((web.Event _) => finish(chosen())).toJS);
    // Fired when the dialog is closed without a choice
    input.addEventListener("cancel", ((web.Event _) => finish(const [])).toJS);
    // iOS only opens the dialog for inputs that are in the document
    web.document.body?.append(input);
    input.click();
    web.window.addEventListener("focus", onFocus);
    return completer.future;
  }

  /// How long after the window regains focus a file dialog counts as
  /// dismissed when neither `change` nor `cancel` came.
  static const _fileCancelFallback = Duration(seconds: 1);

  /// [_fileCancelFallback] for folders, whose `change` waits until the
  /// browser has listed every file.
  static const _folderCancelFallback = Duration(seconds: 4);

  /// Opens `showDirectoryPicker` and walks the chosen folder.
  Future<List<PickedFile>> _pickWithDirectoryPicker() async {
    final web.FileSystemDirectoryHandle folder;
    try {
      final options = {"id": "toxen-import", "mode": "read"}.jsify();
      folder = await web.window
          .callMethod<JSPromise<web.FileSystemDirectoryHandle>>(
            "showDirectoryPicker".toJS,
            options,
          )
          .toDart;
    } catch (error) {
      // The user closed the picker
      if (error.toString().contains("AbortError")) return const [];
      throw ToxenException(
        "Toxen couldn't open the folder ($error). Choose the files instead.",
        cause: error,
      );
    }
    final files = <PickedFile>[];
    try {
      await _walkHandle(folder, folder.name, files);
    } catch (error) {
      throw ToxenException(
        "Toxen couldn't read the folder \"${folder.name}\" ($error).",
        cause: error,
      );
    }
    return files;
  }

  Future<void> _walkHandle(
    web.FileSystemDirectoryHandle directory,
    String path,
    List<PickedFile> into,
  ) async {
    final iterator = (directory as _IterableDirectory).values();
    while (true) {
      final step = await iterator.next().toDart;
      if (step.done) return;
      final handle = step.value as web.FileSystemHandle;
      final childPath = "$path/${handle.name}";
      if (handle.kind == "directory") {
        await _walkHandle(
          handle as web.FileSystemDirectoryHandle,
          childPath,
          into,
        );
      } else {
        final file = await (handle as web.FileSystemFileHandle)
            .getFile()
            .toDart;
        into.add(_WebPickedFile(file, childPath));
      }
    }
  }

  //#endregion

  //#region Drag and drop

  void _onDragOver(web.Event event) {
    final transfer = (event as web.DragEvent).dataTransfer;
    if (transfer == null || !_hasFiles(transfer)) return;
    // Without this the browser opens the dropped file instead of dropping it
    event.preventDefault();
    transfer.dropEffect = "copy";
  }

  void _onDrop(web.Event event) {
    final transfer = (event as web.DragEvent).dataTransfer;
    if (transfer == null || !_hasFiles(transfer)) return;
    event.preventDefault();
    // The entries are only valid during the event, so take them now and read
    // them afterwards.
    final entries = <web.FileSystemEntry>[];
    final loose = <web.File>[];
    final items = transfer.items;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.kind != "file") continue;
      final entry = item.webkitGetAsEntry();
      if (entry != null) {
        entries.add(entry);
      } else {
        final file = item.getAsFile();
        if (file != null) loose.add(file);
      }
    }
    unawaited(_collectDrop(entries, loose));
  }

  static bool _hasFiles(web.DataTransfer transfer) {
    for (final type in transfer.types.toDart) {
      if (type.toDart == "Files") return true;
    }
    return false;
  }

  Future<void> _collectDrop(
    List<web.FileSystemEntry> entries,
    List<web.File> loose,
  ) async {
    final files = <PickedFile>[
      for (final file in loose) _WebPickedFile(file, file.name),
    ];
    for (final entry in entries) {
      try {
        await _walkEntry(entry, files);
      } catch (error) {
        // One unreadable entry shouldn't lose the rest of the drop
        web.console.warn("Toxen couldn't read ${entry.name}: $error".toJS);
      }
    }
    if (files.isNotEmpty && !_drops.isClosed) _drops.add(files);
  }

  Future<void> _walkEntry(
    web.FileSystemEntry entry,
    List<PickedFile> into,
  ) async {
    if (entry.isFile) {
      final file = await _fileOf(entry as web.FileSystemFileEntry);
      final path = entry.fullPath;
      into.add(
        _WebPickedFile(file, path.startsWith("/") ? path.substring(1) : path),
      );
    } else if (entry.isDirectory) {
      final reader = (entry as web.FileSystemDirectoryEntry).createReader();
      while (true) {
        final batch = await _readBatch(reader);
        if (batch.isEmpty) return;
        for (final child in batch) {
          await _walkEntry(child, into);
        }
      }
    }
  }

  /// One `readEntries` call. A directory has to be read until it returns an
  /// empty batch, because browsers hand back at most 100 entries at a time.
  static Future<List<web.FileSystemEntry>> _readBatch(
    web.FileSystemDirectoryReader reader,
  ) {
    final completer = Completer<List<web.FileSystemEntry>>();
    reader.readEntries(
      ((JSArray<web.FileSystemEntry> batch) {
        completer.complete(batch.toDart);
      }).toJS,
      ((JSAny? error) {
        completer.completeError(
          ToxenException("The browser couldn't list a folder ($error)."),
        );
      }).toJS,
    );
    return completer.future;
  }

  static Future<web.File> _fileOf(web.FileSystemFileEntry entry) {
    final completer = Completer<web.File>();
    entry.file(
      ((web.File file) => completer.complete(file)).toJS,
      ((JSAny? error) {
        completer.completeError(
          ToxenException("The browser couldn't open ${entry.name} ($error)."),
        );
      }).toJS,
    );
    return completer.future;
  }

  //#endregion

  static String _extensionOf(String name) {
    final dot = name.lastIndexOf(".");
    return dot < 0 ? "" : name.substring(dot + 1).toLowerCase();
  }
}

/// `FileSystemDirectoryHandle.values()`, which `package:web` doesn't bind.
extension type _IterableDirectory._(JSObject _)
    implements web.FileSystemDirectoryHandle {
  external _AsyncIterator values();
}

/// A JavaScript async iterator.
extension type _AsyncIterator._(JSObject _) implements JSObject {
  external JSPromise<_IteratorStep> next();
}

/// One result of [_AsyncIterator.next].
extension type _IteratorStep._(JSObject _) implements JSObject {
  external bool get done;
  external JSAny? get value;
}

/// A file the browser handed over, read when asked or streamed into OPFS as
/// it is.
final class _WebPickedFile implements BlobPickedFile {
  _WebPickedFile(this._file, this.relativePath);

  final web.File _file;

  @override
  final String relativePath;

  @override
  String get name => _file.name;

  @override
  String? get path => null;

  @override
  int? get sizeBytes => _file.size;

  @override
  Object get blob => OpfsBlob(_file);

  @override
  Future<Uint8List> readBytes() async {
    try {
      final buffer = await _file.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } catch (error) {
      throw ToxenException(_readFailure(error), cause: error);
    }
  }

  /// Why reading the file failed, as a sentence for the user.
  String _readFailure(Object error) {
    final jsError = error.jsify();
    final errorName = jsError != null && jsError.isA<JSObject>()
        ? (jsError as JSObject)["name"]
        : null;
    final kind = errorName != null && errorName.isA<JSString>()
        ? (errorName as JSString).toDart
        : null;
    final isOutOfMemory =
        error is OutOfMemoryError ||
        error is RangeError ||
        kind == "RangeError" ||
        error.toString().toLowerCase().contains("allocation failed");
    if (isOutOfMemory) {
      final megabytes = (_file.size / (1 << 20)).toStringAsFixed(0);
      return "$name ($megabytes MB) is too big for this browser to load into "
          "memory. Close other tabs and try again, or use a smaller file.";
    }
    if (kind == "QuotaExceededError") {
      return "The browser ran out of space while reading $name. Free up "
          "space or remove songs, then try again.";
    }
    return "Toxen couldn't read $name. The browser may have lost access to "
        "it, so choose the file again.";
  }
}
