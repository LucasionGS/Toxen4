import "../platform/toxen_platform.dart";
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
  }) {
    // TODO(builder): build the plan and its report.
    throw UnimplementedError();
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
  }) {
    // TODO(builder): Settings.replaceAll + save, copy themes and statistics,
    // SongLibrary.load(persistRepairs: true).
    throw UnimplementedError();
  }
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
