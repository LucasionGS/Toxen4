import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:desktop_drop/desktop_drop.dart";
// The listener's event types aren't exported by the package
// ignore: implementation_imports
import "package:desktop_drop/src/events.dart";
import "package:file_picker/file_picker.dart";
import "package:flutter/foundation.dart" show debugPrint;
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";
import "package:url_launcher/url_launcher.dart";

import "../storage/local_song_storage.dart";
import "../storage/song_storage.dart";
import "../toxen_exception.dart";
import "android_storage_access.dart";
import "android_update_platform.dart";
import "app_instance.dart";
import "apple_links.dart";
import "audio_service_media_session.dart";
import "channel_app_instance.dart";
import "channel_taskbar.dart";
import "decoding_media_tools.dart";
import "desktop_tray.dart";
import "desktop_window_controller.dart";
import "discord_presence.dart";
import "dropped_files.dart";
import "folder_access.dart";
import "hue_transport.dart";
import "io_folder_access.dart";
import "io_song_pcm_source.dart";
import "io_update_platform.dart";
import "media_session.dart";
import "media_tools.dart";
import "no_discord_presence.dart";
import "no_hue_transport.dart";
import "no_update_platform.dart";
import "process_media_tools.dart";
import "rust_discord_presence.dart";
import "rust_hue_transport.dart";
import "rust_pcm_decoder.dart";
import "save_file_dialog.dart";
import "secret_store.dart";
import "secure_secret_store.dart";
import "song_pcm_source.dart";
import "taskbar.dart";
import "toxen_platform.dart";
import "tray.dart";
import "update_platform.dart";
import "window_controller.dart";

/// The [ToxenPlatform] of this build. Picked by conditional import in
/// `toxen_platform.dart`.
ToxenPlatform createToxenPlatform() => ToxenPlatformIo();

/// [ToxenPlatform] for Linux, Windows, macOS, Android and iOS, over `dart:io`
/// and `path_provider`.
///
/// The Toxen3 data folder is found from `$HOME` like Toxen3 does (it ignores
/// `XDG_DATA_HOME`), so a test run with `HOME` pointed at a scratch folder
/// never sees the real one.
final class ToxenPlatformIo implements ToxenPlatform {
  /// Creates the platform. Call [init] before use.
  ToxenPlatformIo();

  /// How long [fetchText] waits for the connection and for the answer.
  static const _fetchTimeout = Duration(seconds: 15);

  final _drops = StreamController<List<PickedFile>>.broadcast();
  final _androidStorage = AndroidStorageAccess();
  FolderAccess? _appData;
  String? _defaultLibraryFolder;
  MediaTools? _mediaTools;

  @override
  Future<void> init() async {
    final support = await getApplicationSupportDirectory();
    _appData = IoFolderAccess(support.path);
    if (AppleLinks.isSupported) _startAppleLinks();
    if (isDesktop) {
      _attachDrops();
      final temp = await getTemporaryDirectory();
      _defaultLibraryFolder = p.join(_homeFolder, "Music", "ToxenMusic");
      _mediaTools = ProcessMediaTools(
        tempFolder: p.join(temp.path, "toxen-transcode"),
        toolsFolder: p.join(support.path, "tools"),
      );
    } else {
      final documents = await getApplicationDocumentsDirectory();
      final temp = await getTemporaryDirectory();
      _defaultLibraryFolder = p.join(documents.path, "ToxenMusic");
      // No ffmpeg on mobile: toxen_decode decodes what soloud can't open.
      _mediaTools = DecodingMediaTools(
        tempFolder: p.join(temp.path, "toxen-decode"),
        decoder: const RustPcmDecoder(),
      );
    }
  }

  @override
  bool get isDesktop =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  @override
  bool get isMobile => Platform.isAndroid || Platform.isIOS;

  @override
  bool get isWeb => false;

  @override
  bool get canPickFolders => isDesktop || Platform.isAndroid;

  @override
  bool get canOpenFileManager => isDesktop;

  @override
  late final WindowController window = isDesktop
      ? DesktopWindowController()
      : NoWindowController();

  @override
  FolderAccess get appData =>
      _appData ?? (throw StateError("ToxenPlatform.init hasn't run yet."));

  @override
  String? get defaultLibraryFolder => _defaultLibraryFolder;

  @override
  SongStorage openLibrary(String path, {bool readOnly = false}) {
    if (!readOnly && path == _defaultLibraryFolder) {
      try {
        Directory(path).createSync(recursive: true);
      } on FileSystemException {
        // Listing the library reports why it can't be used
      }
    }
    return LocalSongStorage(path, isReadOnly: readOnly);
  }

  @override
  FolderAccess openFolder(String path, {bool readOnly = false}) =>
      IoFolderAccess(path, isReadOnly: readOnly);

  @override
  Future<bool> pathExists(String path) async =>
      await FileSystemEntity.type(path) != FileSystemEntityType.notFound;

  @override
  Future<String?> findToxen3DataFolder() async {
    final String? parent;
    if (Platform.isLinux) {
      parent = p.join(_homeFolder, ".local", "share");
    } else if (Platform.isWindows) {
      parent = Platform.environment["APPDATA"];
    } else if (Platform.isMacOS) {
      parent = p.join(_homeFolder, "Library", "Preferences");
    } else {
      parent = null;
    }
    if (parent == null || parent.isEmpty) return null;
    final folder = p.join(parent, ".toxenData3");
    return await Directory(folder).exists() ? folder : null;
  }

  @override
  Future<String?> pickFolder({String? title}) async {
    if (!canPickFolders) {
      throw const UnsupportedPlatformException(
        "Choosing a library folder isn't available on this platform.",
      );
    }
    // Asked here and not at startup, so the default library in app storage
    // works without it
    if (Platform.isAndroid) await _androidStorage.ensureAllFilesAccess();
    final Uri? picked;
    try {
      picked = await FilePicker.pickDirectory(dialogTitle: title);
    } on Exception catch (error) {
      throw ToxenException("Couldn't open the folder picker ($error).");
    }
    if (picked == null) return null;
    if (picked.scheme == "file") return picked.toFilePath();
    if (!Platform.isAndroid) {
      throw const UnsupportedPlatformException(
        "Toxen can't read that folder directly. Choose a folder in the "
        "device's own storage.",
      );
    }
    final path = AndroidStorageAccess.treeUriToPath(
      picked,
      volumeRoots: await _androidStorage.storageVolumes(),
    );
    if (path == null) {
      throw const UnsupportedPlatformException(
        "Toxen can't read that folder directly. Choose a folder in the "
        "phone's own storage or on its SD card, not in a cloud app.",
      );
    }
    await _checkReadable(path);
    return path;
  }

  /// Lists the first entry of [path], so a folder Toxen can't read fails
  /// here with a clear message instead of as an empty library.
  Future<void> _checkReadable(String path) async {
    try {
      await Directory(path).list().take(1).drain<void>();
    } on FileSystemException catch (error) {
      throw ToxenException(
        "Toxen can't read \"$path\" (${error.osError?.message ?? error.message})."
        " Check that \"All files access\" is allowed for Toxen, or choose "
        "another folder.",
        cause: error,
      );
    }
  }

  @override
  Future<void> openInFileManager(String path) async {
    if (!canOpenFileManager) {
      throw const UnsupportedPlatformException(
        "Showing files in the file manager isn't available on this platform.",
      );
    }
    final String command;
    if (Platform.isWindows) {
      command = "explorer";
    } else if (Platform.isMacOS) {
      command = "open";
    } else {
      command = "xdg-open";
    }
    try {
      await Process.start(command, [path], mode: ProcessStartMode.detached);
    } on ProcessException catch (error) {
      throw ToxenException(
        "Couldn't open \"$path\" with $command (${error.message}).",
        cause: error,
      );
    }
  }

  @override
  Future<List<String>> pickFiles({
    required PickFileKind kind,
    bool allowMultiple = false,
    String? title,
  }) async {
    final picked = await _pick(kind, allowMultiple, title);
    final paths = [for (final file in picked) ?file.path];
    if (picked.isNotEmpty && paths.isEmpty) {
      throw ToxenException(
        "Toxen can't read the chosen files directly. Choose files in the "
        "device's own storage.",
      );
    }
    return paths;
  }

  @override
  Future<List<PickedFile>> pickFileData({
    required PickFileKind kind,
    bool allowMultiple = false,
    String? title,
  }) async {
    final picked = await _pick(kind, allowMultiple, title);
    return [for (final file in picked) _IoPickedFile(file)];
  }

  Future<List<PlatformFile>> _pick(
    PickFileKind kind,
    bool allowMultiple,
    String? title,
  ) async {
    final extensions = kind.extensions;
    final type = extensions == null ? FileType.any : FileType.custom;
    try {
      if (allowMultiple) {
        return await FilePicker.pickFiles(
          dialogTitle: title,
          type: type,
          allowedExtensions: extensions,
        );
      }
      final file = await FilePicker.pickFile(
        dialogTitle: title,
        type: type,
        allowedExtensions: extensions,
      );
      return [?file];
    } on Exception catch (error) {
      throw ToxenException("Couldn't open the file picker ($error).");
    }
  }

  /// Folders come in by drag-and-drop ([fileDrops]), not through a picker.
  @override
  bool get canPickFolderFiles => false;

  @override
  Future<List<PickedFile>> pickFolderFiles({
    required PickFileKind kind,
    String? title,
  }) {
    throw const UnsupportedPlatformException(
      "Adding a folder isn't available here yet. Choose the files instead.",
    );
  }

  @override
  Stream<List<PickedFile>> get fileDrops => _drops.stream;

  @override
  Future<bool> saveFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = "application/octet-stream",
    String? title,
  }) async {
    final saved = await showSaveFileDialog(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      title: title,
    );
    return saved != null;
  }

  //#region Drag and drop

  /// Starts listening for drops on the window (desktop only; Android and iOS
  /// have no drops to receive).
  void _attachDrops() {
    DesktopDrop.instance
      ..init()
      ..addRawDropEventListener(_onDropEvent);
  }

  void _onDropEvent(DropEvent event) {
    if (event is! DropDoneEvent) return;
    final paths = [for (final item in event.files) item.path];
    unawaited(
      expandDroppedPaths(paths).then((files) {
        if (files.isNotEmpty && !_drops.isClosed) _drops.add(files);
      }),
    );
  }

  @override
  void openFiles(List<String> paths) {
    if (paths.isEmpty) return;
    unawaited(
      expandDroppedPaths(paths)
          .then((files) {
            if (files.isNotEmpty && !_drops.isClosed) _drops.add(files);
          })
          .catchError((Object error) {
            debugPrint("Couldn't read the opened files: $error");
          }),
    );
  }

  /// Connects to the macOS and iOS delegate. Files opened with Toxen (Finder
  /// "Open With", Files, a share sheet) and `toxen://` links reach the deep
  /// link handler through [AppleAppInstance]; the streams hold them until it
  /// listens, so starting here early loses nothing.
  void _startAppleLinks() {
    unawaited(
      AppleLinks.instance.start().catchError((Object error) {
        debugPrint("Apple links unavailable: $error");
      }),
    );
  }

  //#endregion

  @override
  Future<DeviceStorageInfo?> deviceStorageInfo() async => null;

  @override
  final SecretStore secrets = SecureSecretStore();

  @override
  Future<void> openExternalUrl(Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) {
      throw ToxenException(
        "Couldn't open $uri in your browser. Open it by hand.",
      );
    }
  }

  @override
  Future<bool> requestPersistentStorage() async => true;

  @override
  Future<String> fetchText(Uri uri) async {
    if (uri.scheme != "http" && uri.scheme != "https") {
      throw ToxenException(
        "Toxen can only download http and https addresses, not \"$uri\".",
      );
    }
    final client = HttpClient()..connectionTimeout = _fetchTimeout;
    try {
      final request = await client.getUrl(uri).timeout(_fetchTimeout);
      final response = await request.close().timeout(_fetchTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw ToxenException(
          "$uri answered with status ${response.statusCode}. Try again "
          "later.",
        );
      }
      return await const Utf8Decoder(allowMalformed: true)
          .bind(response)
          .join()
          .timeout(_fetchTimeout);
    } on IOException catch (error) {
      throw ToxenException(
        "Couldn't download $uri ($error). Check your connection and try "
        "again.",
        cause: error,
      );
    } on TimeoutException catch (error) {
      throw ToxenException(
        "$uri didn't answer in time. Check your connection and try again.",
        cause: error,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  String? get nativeLibraryUnavailableReason => null;

  @override
  MediaTools get mediaTools =>
      _mediaTools ?? (throw StateError("ToxenPlatform.init hasn't run yet."));

  @override
  late final SongPcmSource songPcm = IoSongPcmSource(
    mediaTools: mediaTools,
    pcmDecoder: const RustPcmDecoder(),
  );

  @override
  late final MediaSession mediaSession = AudioServiceMediaSession();

  @override
  late final Tray tray = isDesktop ? DesktopTray() : const NoTray();

  @override
  late final DiscordPresence discordPresence = isDesktop
      ? const RustDiscordPresence()
      : const NoDiscordPresence();

  @override
  late final HueTransport hueTransport = isDesktop || Platform.isAndroid
      ? const RustHueTransport()
      : const NoHueTransport();

  @override
  late final UpdatePlatform updates = isDesktop
      ? IoUpdatePlatform()
      : Platform.isAndroid
      ? AndroidUpdatePlatform()
      : const NoUpdatePlatform();

  @override
  late final AppInstance instance = AppleLinks.isSupported
      ? AppleAppInstance(AppleLinks.instance)
      : ChannelAppInstance();

  @override
  late final Taskbar taskbar = Platform.isWindows
      ? ChannelTaskbar()
      : const NoTaskbar();

  /// The user's home folder from `HOME` (`USERPROFILE` on Windows), as
  /// Toxen3's `os.homedir()` reads it.
  String get _homeFolder {
    final env = Platform.environment;
    return (Platform.isWindows ? env["USERPROFILE"] : env["HOME"]) ?? "";
  }
}

/// A [PickedFile] from `file_picker`, read from its path when it has one.
final class _IoPickedFile implements PickedFile {
  _IoPickedFile(this._file);

  final PlatformFile _file;

  @override
  String get name => _file.name;

  @override
  String get relativePath => _file.name;

  @override
  String? get path => _file.path;

  @override
  int? get sizeBytes => null;

  @override
  Future<Uint8List> readBytes() async {
    try {
      final path = _file.path;
      if (path != null) return await File(path).readAsBytes();
      return await _file.readAsBytes();
    } on Exception catch (error) {
      throw ToxenException(
        "Couldn't read ${_file.name} ($error). Check that the file still "
        "exists.",
        cause: error,
      );
    }
  }
}
