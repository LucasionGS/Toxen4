import "platform/toxen_platform.dart";
import "settings.dart";
import "song_library.dart";

/// Keeps a library that Toxen3 may share read-only until the user has seen
/// the Toxen3 import (`docs/PLAN.md` §6.2: the report is shown before
/// anything is written).
///
/// Static manager. On Toxen4's first desktop run with a Toxen3 data folder,
/// `bootstrap.dart` calls [holdOnFirstRun]. While [isHeld], [loadLibrary]
/// opens the library read-only and saves no repairs, the startup autoplay is
/// skipped and the main screen shows the import. Applying the import
/// replaces the settings, which drops the hold, and loads the library
/// writable; skipping it calls [release].
///
/// The hold is a Toxen4-only key in `settings.json`, so it survives a restart
/// before the user decides. Until the first settings save, a restart is
/// simply another first run.
abstract final class Toxen3ImportGate {
  /// The Toxen4-only `settings.json` key that holds the library. `true`
  /// while held; missing otherwise.
  static const settingName = "toxen3ImportPending";

  /// Whether the library is held read-only until the Toxen3 import is
  /// applied or skipped.
  static bool get isHeld => Settings.raw(settingName) == true;

  /// Holds the library when this is Toxen4's first run on desktop and a
  /// Toxen3 data folder exists. Returns what it found, for the startup step.
  ///
  /// If looking for the folder fails, the library is held anyway and the
  /// error is rethrown: a library that might be Toxen3's is never written
  /// before the user has seen the import.
  static Future<String> holdOnFirstRun(ToxenPlatform platform) async {
    if (isHeld) return "import pending, library read-only";
    if (!Settings.isFirstRun || !platform.isDesktop) return "not first run";
    final String? folder;
    try {
      folder = await platform.findToxen3DataFolder();
    } catch (_) {
      _hold();
      rethrow;
    }
    if (folder == null) return "no Toxen3 data found";
    _hold();
    return "found $folder, library read-only until the import";
  }

  static void _hold() => Settings.setRaw(settingName, true);

  /// Loads the library at [folder] as [SongLibrary.load] does, read-only and
  /// without saving repairs while [isHeld].
  static Future<LibraryLoadReport> loadLibrary(
    ToxenPlatform platform,
    String folder,
  ) {
    final held = isHeld;
    return SongLibrary.load(
      platform.openLibrary(folder, readOnly: held),
      persistRepairs: !held,
    );
  }

  /// Ends the hold after the import was applied or skipped: removes the key,
  /// saves the settings, and reloads the library writable if it is still
  /// open read-only.
  ///
  /// The library is reloaded even when the settings can't be saved; the save
  /// failure is rethrown afterwards as a `SettingsException`. Throws a
  /// `SongStorageException` when the library folder can't be listed.
  static Future<void> release(ToxenPlatform platform) async {
    try {
      if (isHeld) {
        Settings.replaceAll({...Settings.data}..remove(settingName));
        await Settings.save();
      }
    } finally {
      await _reloadWritable(platform);
    }
  }

  static Future<void> _reloadWritable(ToxenPlatform platform) async {
    if (!SongLibrary.isReadOnly) return;
    final folder =
        Settings.get(SettingKeys.libraryDirectory) ??
        platform.defaultLibraryFolder;
    if (folder == null) return;
    await SongLibrary.load(platform.openLibrary(folder));
  }
}
