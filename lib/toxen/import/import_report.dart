/// What a Toxen3 import found or did (`docs/PLAN.md` §6).
///
/// A dry run fills it without writing anything, and the welcome dialog shows
/// it before the user confirms. Counts describe the Toxen3 data as found, so
/// they can be checked against the folder by hand.
final class ImportReport {
  /// Creates a report.
  const ImportReport({
    required this.toxen3DataFolder,
    required this.libraryFolder,
    required this.isDryRun,
    required this.hasSettings,
    required this.settingsMigrations,
    required this.songFolderCount,
    required this.songCount,
    required this.repairedSongCount,
    required this.playlistCount,
    required this.remappedPlaylistSettingsCount,
    required this.themeCount,
    required this.extensionCount,
    required this.hasStatistics,
    required this.problems,
  });

  /// The `.toxenData3` folder read.
  final String toxen3DataFolder;

  /// The library folder from Toxen3's settings, or `null` when there is none.
  final String? libraryFolder;

  /// Whether nothing was written.
  final bool isDryRun;

  /// Whether `settings.json` was found and readable.
  final bool hasSettings;

  /// Names of the Toxen3 migrations applied to the settings.
  final List<String> settingsMigrations;

  /// Non-dot folders in the library, readable or not.
  final int songFolderCount;

  /// Songs that load, including ones without media.
  final int songCount;

  /// Songs whose `info.json` gets a repair (uid, dirname, media pick,
  /// rebuild, or a new uid for a duplicate).
  final int repairedSongCount;

  /// Playlists in `playlists.json`.
  final int playlistCount;

  /// `playlistSettings` entries moved from a playlist name to its id
  /// (`B-08`).
  final int remappedPlaylistSettingsCount;

  /// Themes found (folders and legacy `*.theme.json`).
  final int themeCount;

  /// Extensions found. Their code isn't imported.
  final int extensionCount;

  /// Whether `statistics.json` was found.
  final bool hasStatistics;

  /// Everything the user should know about, in the order found.
  final List<ImportProblem> problems;

  /// The problems of [kind].
  Iterable<ImportProblem> problemsOf(ImportProblemKind kind) =>
      problems.where((problem) => problem.kind == kind);
}

/// One thing an import couldn't carry over as is.
final class ImportProblem {
  /// Creates a problem.
  const ImportProblem(this.kind, this.subject, this.message);

  /// What kind of problem it is.
  final ImportProblemKind kind;

  /// What it is about: a folder name, a uid, a setting key, a theme name.
  final String subject;

  /// A sentence for the user.
  final String message;
}

/// Kinds of [ImportProblem].
enum ImportProblemKind {
  /// `settings.json` isn't valid JSON; defaults are used.
  corruptSettings,

  /// An absolute path in the settings doesn't exist on this machine and is
  /// set to `null` (`libraryDirectory`, `defaultBackgrounds`,
  /// `rainfallImage`).
  missingPath,

  /// A song folder couldn't be read.
  unreadableFolder,

  /// A song folder's uid was already used by an earlier folder; it gets a
  /// new uid and is added wherever the old uid was in a playlist.
  duplicateUid,

  /// A song has no media file and no provider. It is imported and flagged.
  missingMedia,

  /// A song's media format can't be played on this platform.
  unsupportedFormat,

  /// A playlist lists a uid that no song has. The uid is kept.
  unknownPlaylistSong,

  /// A `playlistSettings` entry names no existing playlist. It is kept.
  orphanedPlaylistSettings,

  /// A theme has custom CSS; only its CSS variables can be kept.
  themeCustomCss,

  /// A theme's files couldn't be read or copied; the theme is skipped.
  unreadableTheme,

  /// `playlists.json` couldn't be read; the import leaves it alone.
  unreadablePlaylists,

  /// An extension's code can't run in Toxen4; only its themes are kept.
  extensionDropped,
}
