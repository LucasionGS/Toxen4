import "../storage/song_storage.dart";
import "../toxen_exception.dart";
import "folder_access.dart";
import "media_session.dart";
import "media_tools.dart";
import "memory_folder_access.dart";
import "no_media_tools.dart";
import "toxen_platform.dart";
import "window_controller.dart";

/// The [ToxenPlatform] of this build. Picked by conditional import in
/// `toxen_platform.dart`.
ToxenPlatform createToxenPlatform() => ToxenPlatformWeb();

/// [ToxenPlatform] for the web build.
///
/// Settings and statistics live in memory and the library can't be opened
/// until browser storage (`localStorage` and OPFS) is added. That keeps the
/// web build starting and playing picked files in the meantime.
final class ToxenPlatformWeb implements ToxenPlatform {
  /// Creates the platform.
  ToxenPlatformWeb();

  final _appData = MemoryFolderAccess(path: "memory:toxen4.");

  @override
  Future<void> init() async {}

  @override
  bool get isDesktop => false;

  @override
  bool get isMobile => false;

  @override
  bool get isWeb => true;

  @override
  bool get canPickFolders => false;

  @override
  bool get canOpenFileManager => false;

  @override
  final WindowController window = NoWindowController();

  @override
  FolderAccess get appData => _appData;

  @override
  String? get defaultLibraryFolder => null;

  @override
  SongStorage openLibrary(String path, {bool readOnly = false}) {
    throw const UnsupportedPlatformException(
      "The web app has no library folder yet. Add songs with the file picker.",
    );
  }

  @override
  FolderAccess openFolder(String path, {bool readOnly = false}) {
    throw const UnsupportedPlatformException(
      "Folders can't be opened in the web app.",
    );
  }

  @override
  Future<bool> pathExists(String path) async => false;

  @override
  Future<String?> findToxen3DataFolder() async => null;

  @override
  Future<String?> pickFolder({String? title}) {
    throw const UnsupportedPlatformException(
      "Folders can't be picked in the web app.",
    );
  }

  @override
  Future<void> openInFileManager(String path) {
    throw const UnsupportedPlatformException(
      "The web app can't open the file manager.",
    );
  }

  @override
  Future<List<String>> pickFiles({
    required PickFileKind kind,
    bool allowMultiple = false,
    String? title,
  }) {
    throw const UnsupportedPlatformException(
      "Choosing files isn't available in the web app yet.",
    );
  }

  @override
  Future<String> fetchText(Uri uri) {
    throw const UnsupportedPlatformException(
      "Downloading text isn't available in the web app yet.",
    );
  }

  @override
  MediaTools get mediaTools => const NoMediaTools();

  /// The browser `MediaSession` comes in Phase 6.
  @override
  MediaSession get mediaSession => const NoMediaSession();
}
