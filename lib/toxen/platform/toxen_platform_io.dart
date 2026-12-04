import "dart:io";

import "package:file_picker/file_picker.dart";
import "package:path/path.dart" as p;
import "package:path_provider/path_provider.dart";

import "../storage/local_song_storage.dart";
import "../storage/song_storage.dart";
import "../toxen_exception.dart";
import "folder_access.dart";
import "io_folder_access.dart";
import "media_tools.dart";
import "no_media_tools.dart";
import "process_media_tools.dart";
import "toxen_platform.dart";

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

  FolderAccess? _appData;
  String? _defaultLibraryFolder;
  MediaTools? _mediaTools;

  @override
  Future<void> init() async {
    final support = await getApplicationSupportDirectory();
    _appData = IoFolderAccess(support.path);
    if (isDesktop) {
      final temp = await getTemporaryDirectory();
      _defaultLibraryFolder = p.join(_homeFolder, "Music", "ToxenMusic");
      _mediaTools = ProcessMediaTools(
        tempFolder: p.join(temp.path, "toxen-transcode"),
        toolsFolder: p.join(support.path, "tools"),
      );
    } else {
      final documents = await getApplicationDocumentsDirectory();
      _defaultLibraryFolder = p.join(documents.path, "ToxenMusic");
      _mediaTools = const NoMediaTools();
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
    final Uri? picked;
    try {
      picked = await FilePicker.pickDirectory(dialogTitle: title);
    } on Exception catch (error) {
      throw ToxenException("Couldn't open the folder picker ($error).");
    }
    if (picked == null) return null;
    if (picked.scheme != "file") {
      throw const UnsupportedPlatformException(
        "Toxen can't read that folder directly. Choose a folder in the "
        "device's own storage.",
      );
    }
    return picked.toFilePath();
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
  MediaTools get mediaTools =>
      _mediaTools ?? (throw StateError("ToxenPlatform.init hasn't run yet."));

  /// The user's home folder from `HOME` (`USERPROFILE` on Windows), as
  /// Toxen3's `os.homedir()` reads it.
  String get _homeFolder {
    final env = Platform.environment;
    return (Platform.isWindows ? env["USERPROFILE"] : env["HOME"]) ?? "";
  }
}
