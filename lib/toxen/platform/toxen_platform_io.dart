import "../storage/local_song_storage.dart";
import "../storage/song_storage.dart";
import "folder_access.dart";
import "io_folder_access.dart";
import "media_tools.dart";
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

  @override
  Future<void> init() {
    // TODO(builder): getApplicationSupportDirectory → appData; temp and
    // tools folders for ProcessMediaTools on desktop, NoMediaTools on mobile.
    throw UnimplementedError();
  }

  @override
  bool get isDesktop {
    // TODO(builder): Platform.isLinux || isWindows || isMacOS.
    throw UnimplementedError();
  }

  @override
  bool get isMobile {
    // TODO(builder): Platform.isAndroid || isIOS.
    throw UnimplementedError();
  }

  @override
  bool get isWeb => false;

  @override
  bool get canPickFolders {
    // TODO(builder): desktop and Android.
    throw UnimplementedError();
  }

  @override
  bool get canOpenFileManager {
    // TODO(builder): desktop only.
    throw UnimplementedError();
  }

  @override
  FolderAccess get appData {
    // TODO(builder): IoFolderAccess set by init.
    throw UnimplementedError();
  }

  @override
  String? get defaultLibraryFolder {
    // TODO(builder): ~/Music/ToxenMusic on desktop, app storage on mobile.
    throw UnimplementedError();
  }

  @override
  SongStorage openLibrary(String path, {bool readOnly = false}) =>
      LocalSongStorage(path, isReadOnly: readOnly);

  @override
  FolderAccess openFolder(String path, {bool readOnly = false}) =>
      IoFolderAccess(path, isReadOnly: readOnly);

  @override
  Future<bool> pathExists(String path) {
    // TODO(builder): FileSystemEntity.type != notFound.
    throw UnimplementedError();
  }

  @override
  Future<String?> findToxen3DataFolder() {
    // TODO(builder): the OS table of docs/toxen3-data.md §1.1.
    throw UnimplementedError();
  }

  @override
  Future<String?> pickFolder({String? title}) {
    // TODO(builder): FilePicker.getDirectoryPath.
    throw UnimplementedError();
  }

  @override
  Future<void> openInFileManager(String path) {
    // TODO(builder): xdg-open / explorer / open.
    throw UnimplementedError();
  }

  @override
  MediaTools get mediaTools {
    // TODO(builder): set by init.
    throw UnimplementedError();
  }
}
