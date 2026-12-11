import "dart:typed_data";

import "../media_formats.dart";
import "../storage/song_storage.dart";
import "app_instance.dart";
import "discord_presence.dart";
import "folder_access.dart";
import "hue_transport.dart";
import "media_session.dart";
import "media_tools.dart";
import "picked_file.dart";
import "secret_store.dart";
import "song_pcm_source.dart";
import "taskbar.dart";
import "toxen_platform_io.dart"
    if (dart.library.js_interop) "toxen_platform_web.dart";
import "tray.dart";
import "update_platform.dart";
import "window_controller.dart";

export "picked_file.dart";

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

  /// Opens the file dialog and returns the chosen files with access to their
  /// contents, or an empty list when the user cancels. Unlike [pickFiles]
  /// this works on every platform, web included, so content that gets copied
  /// into Toxen (imported songs, playlist backgrounds) is picked with it.
  ///
  /// Throws a [ToxenException] when the dialog can't be opened.
  Future<List<PickedFile>> pickFileData({
    required PickFileKind kind,
    bool allowMultiple = false,
    String? title,
  });

  /// Asks the user where to save [bytes] as [fileName] and writes them
  /// (`IMP-07`, `IMP-10`): a save dialog on desktop and mobile, a download on
  /// the web. Returns `false` when the user cancels; the web can't tell a
  /// cancelled download and returns `true` once the browser has it.
  ///
  /// Throws a [ToxenException] when the dialog can't be opened or the file
  /// can't be written.
  Future<bool> saveFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = "application/octet-stream",
    String? title,
  });

  /// Whether [pickFolderFiles] is available.
  bool get canPickFolderFiles;

  /// Lets the user choose a folder and returns the files inside it,
  /// recursively, that match [kind], or an empty list when the user cancels
  /// (`WEB-02` "Add a folder"). Each file's [PickedFile.relativePath] starts
  /// with the folder's name.
  ///
  /// Throws an [UnsupportedPlatformException] when [canPickFolderFiles] is
  /// `false`.
  Future<List<PickedFile>> pickFolderFiles({
    required PickFileKind kind,
    String? title,
  });

  /// Files and folders dropped onto the app window, one event per drop, with
  /// folders expanded to the files inside them (`IMP-01`). Never emits on
  /// platforms without drag-and-drop (Android, iOS).
  Stream<List<PickedFile>> get fileDrops;

  /// Imports the files and folders at [paths] as if they were dropped,
  /// through [fileDrops]: the files a launch or a forwarded launch named
  /// (`DSK-04`). Does nothing where there are no local paths (the web).
  void openFiles(List<String> paths);

  /// How much storage the app's data uses, or `null` where that isn't
  /// tracked (everything but web).
  Future<DeviceStorageInfo?> deviceStorageInfo();

  /// Small secrets such as the login session (S-02): the system keychain
  /// natively, `localStorage` on the web.
  SecretStore get secrets;

  /// Opens [uri] in the system browser (the billing checkout). Throws a
  /// [ToxenException] when nothing can open it.
  Future<void> openExternalUrl(Uri uri);

  /// Asks the browser to keep the app's data when storage runs low
  /// (`navigator.storage.persist()`). Returns whether it's persistent now.
  /// Always `true` outside the web, where nothing gets evicted.
  Future<bool> requestPersistentStorage();

  /// Downloads the text at the http or https [uri] as UTF-8. Throws a
  /// [ToxenException] when the request fails or doesn't answer 200, and an
  /// [UnsupportedPlatformException] on the web (Phase 6).
  Future<String> fetchText(Uri uri);

  //#endregion

  /// Why the Rust library (`toxen_native`) can't load here, or `null` when it
  /// can. On web it needs a cross-origin isolated page and would otherwise
  /// hang while loading, so startup skips it with this message.
  String? get nativeLibraryUnavailableReason;

  /// ffmpeg and the other external tools, or [NoMediaTools].
  MediaTools get mediaTools;

  /// Decodes songs for the audio analysis (auto storyboards), or
  /// `NoSongPcmSource` on the web. Check [SongPcmSource.isAvailable].
  SongPcmSource get songPcm;

  /// The OS media session (notification, lock screen, MPRIS, SMTC, media
  /// keys), or [NoMediaSession]. Only `bootstrap.dart` starts it, so the
  /// tools never register one.
  MediaSession get mediaSession;

  /// Discord rich presence (`DIS-*`), or [NoDiscordPresence] where there is
  /// no desktop Discord. Only `bootstrap.dart` connects it.
  DiscordPresence get discordPresence;

  /// The system tray icon (`DSK-23`), or [NoTray] where there is none.
  Tray get tray;

  /// Philips Hue networking (`HUE-*`), or [NoHueTransport] where there is no
  /// UDP. Only `HueManager` uses it.
  HueTransport get hueTransport;

  /// Downloading and installing app updates (`DIST-01`): `IoUpdatePlatform`
  /// on desktops, `AndroidUpdatePlatform` on Android, and `NoUpdatePlatform`
  /// on the web and iOS, where the site or the store delivers them.
  UpdatePlatform get updates;

  /// The launch arguments and the ones later launches forwarded to this
  /// instance (`DSK-04`, `DL-02`), or [NoAppInstance]. Only
  /// `DeepLinkHandler` reads it.
  AppInstance get instance;

  /// The Windows taskbar buttons and progress (`DSK-13`, `DSK-14`), or
  /// [NoTaskbar]. Only `TaskbarBridge` drives it.
  Taskbar get taskbar;
}

/// What [ToxenPlatform.pickFiles] lets the user choose.
enum PickFileKind {
  /// Audio and video files Toxen can import.
  media,

  /// Image files, for backgrounds and themes.
  images,

  /// Subtitle files (`.srt`, `.tst`, `.lrc`, `.vtt`).
  subtitles,

  /// Audio and video files and song packages (`.txz`), the import panel's
  /// choice.
  mediaAndPackages,

  /// Theme files: `.json` and `.zip`.
  themes,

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
      case PickFileKind.mediaAndPackages:
        return [...PickFileKind.media.extensions!, "txz"];
      case PickFileKind.themes:
        return const ["json", "zip"];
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
