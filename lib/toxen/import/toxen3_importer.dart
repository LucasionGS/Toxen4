import "dart:convert";

import "../library_index.dart";
import "../media_formats.dart";
import "../platform/folder_access.dart";
import "../platform/toxen_platform.dart";
import "../playlist.dart";
import "../playlist_settings_keys.dart";
import "../playlists.dart";
import "../settings.dart";
import "../settings_migrations.dart";
import "../song.dart";
import "../song_library.dart";
import "../statistics.dart";
import "../storage/song_storage.dart";
import "../toxen_exception.dart";
import "import_report.dart";

export "import_report.dart";

/// Imports a Toxen3 installation (`docs/PLAN.md` §6, `docs/toxen3-data.md`
/// §8).
///
/// Two steps: [dryRun] reads everything and builds an [ImportReport] without
/// writing, then [apply] carries out that plan. The Toxen3 data folder is
/// always opened read-only. On desktop the library folder is shared in place:
/// Toxen4 points `libraryDirectory` at it and repairs it like a normal load
/// (missing uids, duplicate uids, playlist settings keys). [Toxen3ImportMode.copy]
/// copies the songs into a Toxen4-owned folder instead, for mobile.
///
/// Never deletes anything.
final class Toxen3Importer {
  /// Creates an importer that reaches files through [platform].
  Toxen3Importer(this.platform);

  /// File access, the app data folder and the library storage.
  final ToxenPlatform platform;

  static const _themesFolder = "themes";
  static const _extensionsFolder = "extensions";
  static const _legacyThemeSuffix = ".theme.json";
  static const _legacyThemeCssSuffix = ".theme.css";

  /// The Toxen3 data folder at its usual place, or `null`.
  Future<String?> locate() => platform.findToxen3DataFolder();

  /// Reads [toxen3DataFolder] and its library and plans the import, writing
  /// nothing.
  ///
  /// Reads, in order: `settings.json` (Toxen3 migrations applied in memory,
  /// absolute paths checked), `themes/`, `extensions/*/extension.json`,
  /// `statistics.json`, the library (listing, repairs and uid index, both in
  /// memory), `playlists.json` (name → id remap of `playlistSettings`).
  /// [libraryFolder] overrides the library named in the settings. Throws an
  /// [ImportException] when [toxen3DataFolder] doesn't exist.
  Future<Toxen3ImportPlan> dryRun(
    String toxen3DataFolder, {
    String? libraryFolder,
    Toxen3ImportMode mode = Toxen3ImportMode.shareInPlace,
  }) async {
    if (!await platform.pathExists(toxen3DataFolder)) {
      throw ImportException(
        "The Toxen3 data folder \"$toxen3DataFolder\" doesn't exist. Choose "
        "the folder named .toxenData3, or start Toxen without importing.",
      );
    }
    final data = platform.openFolder(toxen3DataFolder, readOnly: true);
    final problems = <ImportProblem>[];

    final settingsFile = await _readSettings(data, problems);
    final settings = settingsFile.settings;
    final migrations = migrateSettings(settings, isDesktop: platform.isDesktop);
    await _clearMissingPaths(settings, problems);

    final library =
        libraryFolder ??
        _stringOf(settings["libraryDirectory"]) ??
        platform.defaultLibraryFolder;
    if (library != null) settings["libraryDirectory"] = library;

    final themes = await _findThemes(data, problems);
    final extensionCount = await _scanExtensions(data, problems);
    final hasStatistics = await data.exists(Statistics.fileName);
    final libraryScan = library == null
        ? const _LibraryScan()
        : await _scanLibrary(library, problems);

    return Toxen3ImportPlan(
      mode: mode,
      settings: settings,
      report: ImportReport(
        toxen3DataFolder: toxen3DataFolder,
        libraryFolder: library,
        isDryRun: true,
        hasSettings: settingsFile.isFound,
        settingsMigrations: [
          for (final migration in migrations) migration.name,
        ],
        songFolderCount: libraryScan.songFolderCount,
        songCount: libraryScan.songCount,
        repairedSongCount: libraryScan.repairedSongCount,
        playlistCount: libraryScan.playlistCount,
        remappedPlaylistSettingsCount: libraryScan.remappedCount,
        themeCount: themes.length,
        extensionCount: extensionCount,
        hasStatistics: hasStatistics,
        problems: problems,
      ),
    );
  }

  /// Carries out [plan]: writes Toxen4's `settings.json` (with
  /// `libraryDirectory` pointing at the library), copies `themes/` (legacy
  /// `*.theme.json` converted to the folder layout) and `statistics.json`
  /// into the app data folder, then loads the library with repairs saved.
  ///
  /// [onStep] gets a short label per step for the progress UI. Returns the
  /// report of what was written. Throws an [ImportException] when a step
  /// fails; earlier steps stay done.
  Future<ImportReport> apply(
    Toxen3ImportPlan plan, {
    void Function(String step)? onStep,
  }) async {
    if (plan.mode == Toxen3ImportMode.copy) {
      throw const ImportException(
        "Copying a Toxen3 library into Toxen isn't available yet. Import "
        "the library in place on desktop instead.",
      );
    }
    final report = plan.report;
    final data = platform.openFolder(report.toxen3DataFolder, readOnly: true);
    final appData = platform.appData;
    final problems = [...report.problems];

    onStep?.call("Settings");
    try {
      Settings.replaceAll(plan.settings);
      await Settings.save();
    } on ToxenException catch (error) {
      throw ImportException(error.message, cause: error);
    }

    onStep?.call("Themes");
    final themes = await _findThemes(data, []);
    var themeCount = 0;
    for (final theme in themes) {
      try {
        await _copyTheme(data, appData, theme);
        themeCount++;
      } on ToxenException catch (error) {
        problems.add(
          ImportProblem(
            ImportProblemKind.unreadableTheme,
            theme.name,
            error.message,
          ),
        );
      }
    }

    onStep?.call("Statistics");
    if (report.hasStatistics) {
      try {
        final bytes = await data.readBytes(Statistics.fileName);
        if (bytes != null) {
          await appData.writeBytes(Statistics.fileName, bytes);
          await Statistics.load(appData);
        }
      } on ToxenException catch (error) {
        throw ImportException(
          "Couldn't copy ${Statistics.fileName}: ${error.message}",
          cause: error,
        );
      }
    }

    final library = report.libraryFolder;
    if (library == null) {
      return _withProblems(report, problems, themeCount: themeCount);
    }
    onStep?.call("Library");
    final LibraryLoadReport loaded;
    try {
      loaded = await SongLibrary.load(
        platform.openLibrary(library),
        persistRepairs: true,
      );
    } on ToxenException catch (error) {
      throw ImportException(error.message, cause: error);
    }
    for (final failure in loaded.saveFailures) {
      problems.add(
        ImportProblem(
          ImportProblemKind.unreadableFolder,
          failure.folderName,
          "Couldn't save its repairs: ${failure.reason}",
        ),
      );
    }
    final playlistsProblem = loaded.playlistsProblem;
    if (playlistsProblem != null) {
      problems.add(
        ImportProblem(
          ImportProblemKind.unreadablePlaylists,
          Playlists.fileName,
          playlistsProblem,
        ),
      );
    }
    return _withProblems(
      report,
      problems,
      themeCount: themeCount,
      songCount: loaded.songCount,
      repairedSongCount: loaded.repairedCount,
      playlistCount: Playlists.all.length,
    );
  }

  ImportReport _withProblems(
    ImportReport report,
    List<ImportProblem> problems, {
    required int themeCount,
    int? songCount,
    int? repairedSongCount,
    int? playlistCount,
  }) => ImportReport(
    toxen3DataFolder: report.toxen3DataFolder,
    libraryFolder: report.libraryFolder,
    isDryRun: false,
    hasSettings: report.hasSettings,
    settingsMigrations: report.settingsMigrations,
    songFolderCount: report.songFolderCount,
    songCount: songCount ?? report.songCount,
    repairedSongCount: repairedSongCount ?? report.repairedSongCount,
    playlistCount: playlistCount ?? report.playlistCount,
    remappedPlaylistSettingsCount: report.remappedPlaylistSettingsCount,
    themeCount: themeCount,
    extensionCount: report.extensionCount,
    hasStatistics: report.hasStatistics,
    problems: problems,
  );

  //#region Settings

  Future<({Map<String, Object?> settings, bool isFound})> _readSettings(
    FolderAccess data,
    List<ImportProblem> problems,
  ) async {
    final String? text;
    try {
      text = await data.readText(Settings.fileName);
    } on Exception catch (error) {
      throw ImportException(
        "Couldn't read ${Settings.fileName} in ${data.path}: $error Check "
        "that Toxen can read the folder.",
        cause: error,
      );
    }
    if (text == null) return (settings: <String, Object?>{}, isFound: false);
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) {
        return (settings: decoded, isFound: true);
      }
    } on FormatException {
      // Reported below
    }
    problems.add(
      const ImportProblem(
        ImportProblemKind.corruptSettings,
        Settings.fileName,
        "settings.json isn't valid JSON, so Toxen's default settings are "
        "used. Toxen3 keeps a copy named settings.json.corrupt next to it.",
      ),
    );
    return (settings: <String, Object?>{}, isFound: false);
  }

  /// Sets absolute paths that don't exist on this machine to `null` (and
  /// drops them from `defaultBackgrounds`), reporting each. Web addresses
  /// are kept.
  Future<void> _clearMissingPaths(
    Map<String, Object?> settings,
    List<ImportProblem> problems,
  ) async {
    for (final key in ["libraryDirectory", "rainfallImage"]) {
      final path = _stringOf(settings[key]);
      if (path == null || await _isUsable(path)) continue;
      settings[key] = null;
      problems.add(_missingPath(key, path));
    }
    final backgrounds = settings["defaultBackgrounds"];
    if (backgrounds is List<Object?>) {
      final kept = <Object?>[];
      for (final entry in backgrounds) {
        if (entry is String && !await _isUsable(entry)) {
          problems.add(_missingPath("defaultBackgrounds", entry));
        } else {
          kept.add(entry);
        }
      }
      settings["defaultBackgrounds"] = kept;
    }
  }

  /// Whether [path] is a web address (kept as is) or exists here.
  Future<bool> _isUsable(String path) async =>
      path.contains("://") || await platform.pathExists(path);

  ImportProblem _missingPath(String key, String path) => ImportProblem(
    ImportProblemKind.missingPath,
    key,
    "\"$path\" doesn't exist on this machine, so $key doesn't use it.",
  );

  String? _stringOf(Object? value) =>
      value is String && value.isNotEmpty ? value : null;

  //#endregion

  //#region Themes and extensions

  /// The themes in `themes/`: folders that hold a `theme.json` and legacy
  /// `*.theme.json` files, once per name (the folder wins).
  Future<List<_ThemeSource>> _findThemes(
    FolderAccess data,
    List<ImportProblem> problems,
  ) async {
    final entries = await data.list(_themesFolder);
    final folders = {
      for (final entry in entries)
        if (entry.isDirectory) entry.name,
    };
    final sources = <_ThemeSource>[];
    for (final entry in entries) {
      final _ThemeSource source;
      if (entry.isDirectory) {
        final themeFile = "$_themesFolder/${entry.name}/theme.json";
        if (!await data.exists(themeFile)) continue;
        source = _ThemeSource(entry.name, isLegacy: false);
      } else if (entry.name.endsWith(_legacyThemeSuffix)) {
        final name = entry.name.substring(
          0,
          entry.name.length - _legacyThemeSuffix.length,
        );
        if (name.isEmpty || folders.contains(name)) continue;
        source = _ThemeSource(name, isLegacy: true);
      } else {
        continue;
      }
      if (await _checkTheme(data, source, problems)) sources.add(source);
    }
    sources.sort((a, b) => a.name.compareTo(b.name));
    return sources;
  }

  /// Whether the theme's JSON is valid, reporting custom CSS and errors.
  Future<bool> _checkTheme(
    FolderAccess data,
    _ThemeSource theme,
    List<ImportProblem> problems,
  ) async {
    final base = "$_themesFolder/${theme.name}";
    final jsonPath = theme.isLegacy
        ? "$base$_legacyThemeSuffix"
        : "$base/theme.json";
    final cssPath = theme.isLegacy
        ? "$base$_legacyThemeCssSuffix"
        : "$base/custom.css";
    try {
      final decoded = jsonDecode(await data.readText(jsonPath) ?? "");
      if (decoded is! Map<String, Object?>) {
        throw const FormatException("It isn't a JSON object.");
      }
      final inline = decoded["customCSS"];
      final external = await data.readText(cssPath);
      final hasCss =
          (inline is String && inline.trim().isNotEmpty) ||
          (external != null && external.trim().isNotEmpty);
      if (hasCss) {
        problems.add(
          ImportProblem(
            ImportProblemKind.themeCustomCss,
            theme.name,
            "It has custom CSS. Only its colour values can be used in Toxen.",
          ),
        );
      }
      return true;
    } on FormatException catch (error) {
      problems.add(
        ImportProblem(
          ImportProblemKind.unreadableTheme,
          theme.name,
          "Its theme file isn't valid (${error.message}), so the theme is "
          "skipped.",
        ),
      );
    } on ToxenException catch (error) {
      problems.add(
        ImportProblem(
          ImportProblemKind.unreadableTheme,
          theme.name,
          error.message,
        ),
      );
    }
    return false;
  }

  Future<void> _copyTheme(
    FolderAccess data,
    FolderAccess appData,
    _ThemeSource theme,
  ) async {
    final base = "$_themesFolder/${theme.name}";
    if (!theme.isLegacy) {
      await _copyFolder(data, appData, base);
      return;
    }
    final json = await data.readText("$base$_legacyThemeSuffix");
    if (json != null) await appData.writeText("$base/theme.json", json);
    final css = await data.readText("$base$_legacyThemeCssSuffix");
    if (css != null) await appData.writeText("$base/custom.css", css);
  }

  Future<void> _copyFolder(
    FolderAccess data,
    FolderAccess appData,
    String relPath,
  ) async {
    for (final entry in await data.list(relPath)) {
      final path = "$relPath/${entry.name}";
      if (entry.isDirectory) {
        await _copyFolder(data, appData, path);
        continue;
      }
      final bytes = await data.readBytes(path);
      if (bytes != null) await appData.writeBytes(path, bytes);
    }
  }

  /// Counts `extensions/*/extension.json` with an id and name and reports
  /// each as dropped.
  Future<int> _scanExtensions(
    FolderAccess data,
    List<ImportProblem> problems,
  ) async {
    var count = 0;
    final entries = await data.list(_extensionsFolder);
    entries.sort((a, b) => a.name.compareTo(b.name));
    for (final entry in entries) {
      if (!entry.isDirectory || entry.name.startsWith(".")) continue;
      final Object? manifest;
      try {
        final text = await data.readText(
          "$_extensionsFolder/${entry.name}/extension.json",
        );
        if (text == null) continue;
        manifest = jsonDecode(text);
      } on FormatException {
        continue;
      }
      if (manifest is! Map<String, Object?>) continue;
      final id = _stringOf(manifest["id"]);
      if (id == null || _stringOf(manifest["name"]) == null) continue;
      count++;
      problems.add(
        ImportProblem(
          ImportProblemKind.extensionDropped,
          id,
          "Extensions are code for Toxen3 and can't run in Toxen, so it "
          "isn't imported.",
        ),
      );
    }
    return count;
  }

  //#endregion

  //#region Library

  /// Lists the library and its playlists at [library] read-only and applies
  /// the load repairs in memory, as [SongLibrary.load] would, without
  /// touching [SongLibrary] or [Playlists].
  Future<_LibraryScan> _scanLibrary(
    String library,
    List<ImportProblem> problems,
  ) async {
    final storage = platform.openLibrary(library, readOnly: true);
    final SongListing listing;
    try {
      listing = await storage.listSongs();
    } on SongStorageException catch (error) {
      problems.add(
        ImportProblem(
          ImportProblemKind.unreadableFolder,
          library,
          error.message,
        ),
      );
      return const _LibraryScan();
    }
    for (final skipped in listing.skipped) {
      problems.add(
        ImportProblem(
          ImportProblemKind.unreadableFolder,
          skipped.folderName,
          skipped.reason,
        ),
      );
    }

    final index = buildLibraryIndex(
      listing.songs,
      newUid: (taken) => Song.generateUid(taken: taken),
    );
    for (final change in index.reassigned) {
      problems.add(
        ImportProblem(
          ImportProblemKind.duplicateUid,
          change.folderName,
          "Its uid ${change.oldUid} is used by an earlier folder, so it gets "
          "a new one and is added to every playlist that lists the old uid.",
        ),
      );
    }

    final songs = <Song>[];
    final repairedFolders = <String>{};
    for (final listed in index.byUid.values) {
      try {
        final song = Song.fromJson(listed.info);
        songs.add(song);
        if (listed.repairs.isNotEmpty) repairedFolders.add(listed.folderName);
      } on ToxenException catch (error) {
        problems.add(
          ImportProblem(
            ImportProblemKind.unreadableFolder,
            listed.folderName,
            error.message,
          ),
        );
      }
    }
    final canTranscode = platform.mediaTools.canTranscode;
    for (final song in songs) {
      final media = song.paths.media;
      if (song.isMissingMedia) {
        problems.add(
          ImportProblem(
            ImportProblemKind.missingMedia,
            song.paths.dirname ?? song.uid,
            "It has no audio or video file. It is imported and marked.",
          ),
        );
      } else if (media != null &&
          MediaPlaybackRoute.of(media, canTranscode: canTranscode) ==
              MediaPlaybackRoute.unsupported) {
        problems.add(
          ImportProblem(
            ImportProblemKind.unsupportedFormat,
            song.paths.dirname ?? song.uid,
            "Its format ($media) can't be played on this device.",
          ),
        );
      }
    }

    final playlists = await _readPlaylists(storage, problems);
    final knownUids = {for (final song in songs) song.uid};
    for (final playlist in playlists) {
      final unknown = playlist.songList
          .where((uid) => !knownUids.contains(uid))
          .length;
      if (unknown == 0) continue;
      problems.add(
        ImportProblem(
          ImportProblemKind.unknownPlaylistSong,
          playlist.name,
          "It lists $unknown songs that aren't in the library.",
        ),
      );
    }

    final keys = [
      for (final playlist in playlists) (id: playlist.id, name: playlist.name),
    ];
    var remapped = 0;
    for (final song in songs) {
      if (song.unmatchedPlaylistSettings.isEmpty) continue;
      final stored = song.unmatchedPlaylistSettings;
      final split = splitPlaylistSettings(stored, keys);
      remapped += split.byId.keys.where((id) => !stored.containsKey(id)).length;
      if (split.changed) repairedFolders.add(song.paths.dirname ?? song.uid);
      for (final orphan in split.unmatched.keys) {
        problems.add(
          ImportProblem(
            ImportProblemKind.orphanedPlaylistSettings,
            song.paths.dirname ?? song.uid,
            "Its settings for \"$orphan\" belong to no playlist. They are "
            "kept.",
          ),
        );
      }
    }

    return _LibraryScan(
      songFolderCount: listing.songs.length + listing.skipped.length,
      songCount: songs.length,
      repairedSongCount: repairedFolders.length,
      playlistCount: playlists.length,
      remappedCount: remapped,
    );
  }

  Future<List<Playlist>> _readPlaylists(
    SongStorage storage,
    List<ImportProblem> problems,
  ) async {
    try {
      final text = await storage.readLibraryText(Playlists.fileName);
      if (text == null || text.trim().isEmpty) return const [];
      final decoded = jsonDecode(text);
      if (decoded is! List<Object?>) {
        throw const FormatException("The file isn't a JSON array.");
      }
      return [
        for (final entry in decoded)
          if (entry is Map<String, Object?>)
            Playlist.fromJson(entry)
          else
            throw const FormatException("An entry isn't a JSON object."),
      ];
    } on FormatException catch (error) {
      problems.add(_playlistsProblem(error.message));
    } on ToxenException catch (error) {
      problems.add(_playlistsProblem(error.message));
    }
    return const [];
  }

  ImportProblem _playlistsProblem(String reason) => ImportProblem(
    ImportProblemKind.unreadablePlaylists,
    Playlists.fileName,
    "Couldn't read it ($reason). Toxen leaves the file alone until it is "
    "fixed.",
  );

  //#endregion
}

/// A theme found in the Toxen3 `themes/` folder.
final class _ThemeSource {
  const _ThemeSource(this.name, {required this.isLegacy});

  final String name;

  /// Whether it is a pre-2.5 `<name>.theme.json` file, not a folder.
  final bool isLegacy;
}

/// What a dry run found in the library and its playlists.
final class _LibraryScan {
  const _LibraryScan({
    this.songFolderCount = 0,
    this.songCount = 0,
    this.repairedSongCount = 0,
    this.playlistCount = 0,
    this.remappedCount = 0,
  });

  final int songFolderCount;
  final int songCount;
  final int repairedSongCount;
  final int playlistCount;
  final int remappedCount;
}

/// Where the imported library lives.
enum Toxen3ImportMode {
  /// Use the Toxen3 library folder in place (desktop).
  shareInPlace,

  /// Copy the songs into Toxen4's own library folder (mobile).
  copy,
}

/// The result of [Toxen3Importer.dryRun], handed to [Toxen3Importer.apply].
final class Toxen3ImportPlan {
  /// Creates a plan.
  const Toxen3ImportPlan({
    required this.report,
    required this.mode,
    required this.settings,
  });

  /// What the import will do, for the user to confirm.
  final ImportReport report;

  /// How the library is imported.
  final Toxen3ImportMode mode;

  /// Toxen3's settings with migrations applied and missing paths cleared,
  /// ready to become Toxen4's.
  final Map<String, Object?> settings;
}
