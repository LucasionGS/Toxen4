import "../media_formats.dart";
import "../storage/song_storage.dart";
import "folder_access.dart";
import "media_session.dart";
import "media_tools.dart";
import "toxen_platform_io.dart"
    if (dart.library.js_interop) "toxen_platform_web.dart";
import "window_controller.dart";

/// What this platform can do, and the platform services shared code uses.
///
/// The Dart form of Toxen3's `toxenapi`: shared code never touches the file
/// system or OS integrations directly. [ToxenPlatform.create] picks the
/// native or web implementation by conditional import, and `bootstrap.dart`
/// calls it once. Widgets check capabilities such as [canPickFolders]
/// instead of the platform name.
abstract interface class ToxenPlatform {
  /// The implementation for the platform this build runs on. Call [init]
  /// before using it.
  static ToxenPlatform create() => createToxenPlatform();

  /// Resolves the app data folder and creates the platform services. Called
  /// once at startup, before [Settings] loads.
  Future<void> init();

  //#region Capabilities

  /// Whether this is the Linux, Windows or macOS app.
  bool get isDesktop;

  /// Whether this is the Android or iOS app.
  bool get isMobile;

  /// Whether this is the web build.
  bool get isWeb;

  /// Whether the user can choose a library folder (`LIB-02`). `false` on iOS
  /// and web.
  bool get canPickFolders;

  /// Whether files can be revealed in the system file manager.
  bool get canOpenFileManager;

  //#endregion

  /// The app window: frameless chrome, fullscreen, mini-player. Check
  /// `window.isAvailable` before showing window controls.
  WindowController get window;

  //#region Folders

  /// Toxen4's own data folder (`DSK-15`): `settings.json`, `statistics.json`,
  /// `themes/`. On Linux `~/.local/share/dev.ionnet.toxen`; on web a
  /// `localStorage` namespace prefixed `toxen4.`.
  FolderAccess get appData;

  /// The library folder used when settings name none (`DSK-16`):
  /// `~/Music/ToxenMusic` on desktop, a folder in app storage on mobile,
  /// `null` on web.
  String? get defaultLibraryFolder;

  /// Opens the song library at [path] (`LIB-01`). With [readOnly], every
  /// write throws, which a dry-run import relies on.
  SongStorage openLibrary(String path, {bool readOnly = false});

  /// Opens any folder for file access, such as a Toxen3 data folder.
  FolderAccess openFolder(String path, {bool readOnly = false});

  /// Whether a file or folder exists at the absolute [path]. Used to check
  /// absolute paths in imported settings.
  Future<bool> pathExists(String path);

  /// The Toxen3 data folder (`.toxenData3`) at its usual place for this OS,
  /// or `null` when there is none (`docs/toxen3-data.md` §1.1).
  Future<String?> findToxen3DataFolder();

  /// Opens the system folder picker and returns the chosen folder, or `null`
  /// when cancelled. Throws an [UnsupportedPlatformException] when
  /// [canPickFolders] is false.
  Future<String?> pickFolder({String? title});

  /// Shows [path] in the system file manager. Throws an
  /// [UnsupportedPlatformException] when [canOpenFileManager] is false.
  Future<void> openInFileManager(String path);

  /// Opens the system file dialog for [kind] and returns the absolute paths
  /// of the chosen files, empty when cancelled. Without [allowMultiple] at
  /// most one path comes back. Throws an [UnsupportedPlatformException] on
  /// the web, and a [ToxenException] when the dialog fails or a chosen file
  /// has no path on disk.
  Future<List<String>> pickFiles({
    required PickFileKind kind,
    bool allowMultiple = false,
    String? title,
  });

  /// Downloads the text at the http or https [uri] as UTF-8. Throws a
  /// [ToxenException] when the request fails or doesn't answer 200, and an
  /// [UnsupportedPlatformException] on the web (Phase 6).
  Future<String> fetchText(Uri uri);

  //#endregion

  /// ffmpeg and the other external tools, or [NoMediaTools].
  MediaTools get mediaTools;

  /// The OS media session (notification, lock screen, MPRIS, SMTC, media
  /// keys), or [NoMediaSession]. Only `bootstrap.dart` starts it, so the
  /// tools never register one.
  MediaSession get mediaSession;
}

/// What [ToxenPlatform.pickFiles] lets the user choose.
enum PickFileKind {
  /// Audio and video files Toxen can import.
  media,

  /// Image files, for backgrounds and themes.
  images,

  /// Subtitle files (`.srt`, `.tst`, `.lrc`, `.vtt`).
  subtitles,

  /// Any file.
  any;

  /// The extensions the dialog filters by, lower-case without the dot, or
  /// `null` for no filter.
  List<String>? get extensions {
    final Set<String> dotted;
    switch (this) {
      case PickFileKind.media:
        dotted = {
          ...nativeAudioExtensions,
          ...transcodedAudioExtensions,
          ...nativeVideoExtensions,
          ...transcodedVideoExtensions,
        };
      case PickFileKind.images:
        dotted = imageExtensions;
      case PickFileKind.subtitles:
        dotted = subtitleExtensions;
      case PickFileKind.any:
        return null;
    }
    return [for (final extension in dotted) extension.substring(1)];
  }
}
