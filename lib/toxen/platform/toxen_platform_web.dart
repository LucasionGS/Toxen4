import "dart:typed_data";

import "package:desktop_drop/desktop_drop.dart";
import "package:web/web.dart" as web;

import "../media_session_bridge.dart";
import "../song_library.dart";
import "../storage/song_storage.dart";
import "../toxen_exception.dart";
import "app_instance.dart";
import "discord_presence.dart";
import "folder_access.dart";
import "hue_transport.dart";
import "media_session.dart";
import "media_tools.dart";
import "no_discord_presence.dart";
import "no_hue_transport.dart";
import "no_media_tools.dart";
import "no_song_pcm_source.dart";
import "no_update_platform.dart";
import "save_file_dialog.dart";
import "secret_store.dart";
import "song_pcm_source.dart";
import "taskbar.dart";
import "toxen_platform.dart";
import "tray.dart";
import "update_platform.dart";
import "web/web_fetch.dart";
import "web/web_file_input.dart";
import "web/web_isolation.dart";
import "web/web_media_session.dart";
import "web/web_secret_store.dart";
import "web/web_storage.dart";
import "window_controller.dart";

/// The [ToxenPlatform] of this build. Picked by conditional import in
/// `toxen_platform.dart`.
ToxenPlatform createToxenPlatform() => ToxenPlatformWeb();

/// [ToxenPlatform] for the web build.
///
/// App data and the song library live in the origin private file system
/// (OPFS), in the same `library/<folder>/` layout as Toxen3's device library
/// (`WEB-01`). Songs come in through the file picker, the folder picker and
/// drag-and-drop (`WEB-02`). Where OPFS is missing, everything is kept in
/// memory for the session and [WebStorage.isPersistent] says so.
final class ToxenPlatformWeb implements ToxenPlatform {
  /// Creates the platform.
  ToxenPlatformWeb();

  late final FolderAccess _appData;
  final _fileInput = WebFileInput();

  @override
  Future<void> init() async {
    _appData = await WebStorage.openAppData();
    _fileInput.attach();
    // The drag-and-drop plugin (desktop only in use) registers page handlers
    // on the web too and reports every drag to this channel, so it needs a
    // receiver or each drag logs an error. WebFileInput takes the drops.
    DesktopDrop.instance.init();
  }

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
  String? get defaultLibraryFolder => WebStorage.libraryFolder;

  @override
  SongStorage openLibrary(String path, {bool readOnly = false}) =>
      WebStorage.openLibrary(path, readOnly: readOnly);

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
      "The web app can't refer to files by path. Settings that point at a "
      "file aren't available here.",
    );
  }

  @override
  Future<List<PickedFile>> pickFileData({
    required PickFileKind kind,
    bool allowMultiple = false,
    String? title,
  }) => _fileInput.pickFiles(kind: kind, allowMultiple: allowMultiple);

  @override
  bool get canPickFolderFiles => _fileInput.canPickFolder;

  @override
  Future<List<PickedFile>> pickFolderFiles({
    required PickFileKind kind,
    String? title,
  }) => _fileInput.pickFolder(kind: kind);

  @override
  Stream<List<PickedFile>> get fileDrops => _fileInput.drops;

  @override
  void openFiles(List<String> paths) {}

  @override
  Future<bool> saveFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = "application/octet-stream",
    String? title,
  }) async {
    await showSaveFileDialog(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      title: title,
    );
    return true;
  }

  @override
  Future<DeviceStorageInfo?> deviceStorageInfo() => WebStorage.info();

  @override
  final SecretStore secrets = WebSecretStore();

  @override
  Future<void> openExternalUrl(Uri uri) async {
    final opened = web.window.open(uri.toString(), "_blank", "noopener");
    if (opened == null) {
      throw ToxenException(
        "The browser blocked the new tab. Allow pop-ups for this site, or open $uri by hand.",
      );
    }
  }

  @override
  Future<bool> requestPersistentStorage() => WebStorage.persist();

  @override
  Future<String> fetchText(Uri uri) => webFetchText(uri);

  @override
  String? get nativeLibraryUnavailableReason =>
      webNativeLibraryUnavailableReason();

  @override
  MediaTools get mediaTools => const NoMediaTools();

  @override
  SongPcmSource get songPcm => const NoSongPcmSource();

  @override
  DiscordPresence get discordPresence => const NoDiscordPresence();

  @override
  Tray get tray => const NoTray();

  @override
  HueTransport get hueTransport => const NoHueTransport();

  @override
  UpdatePlatform get updates => const NoUpdatePlatform();

  @override
  AppInstance get instance => const NoAppInstance();

  @override
  Taskbar get taskbar => const NoTaskbar();

  @override
  late final MediaSession mediaSession = createWebMediaSession(
    readArtwork: _readArtwork,
  );

  /// Reads the `toxen-song:` artwork URIs [songBackgroundArtwork] gives for
  /// songs in OPFS, through the song's storage.
  static Future<Uint8List?> _readArtwork(Uri uri) async {
    final location = SongFileUri.parse(uri);
    if (location == null) return readOpfsArtwork(uri);
    final song = SongLibrary.getSong(location.uid);
    if (song == null) return null;
    return song.storage?.readBytes(song, location.relPath);
  }
}
