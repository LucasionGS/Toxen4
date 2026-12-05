import "../media_formats.dart";
import "../platform/picked_file.dart";
import "../result.dart";
import "../song.dart";
import "../song_library.dart";
import "../storage/song_file_names.dart";
import "../storage/utf8_text.dart";
import "../theme/themes.dart";
import "../toxen_exception.dart";
import "theme_package.dart";
import "txz_package.dart";

/// What a drop or file choice contained, sorted by how each file is handled
/// (`IMP-01`, `IMP-03`, Toxen3 `System.handleImportedFiles`). Pure.
///
/// Media files and song packages become new songs. Images, subtitle files
/// and storyboards belong to the current song, but only when the drop holds
/// no song files, since a drop of songs with their covers shouldn't change
/// the playing song. Theme files install a theme. Anything else is
/// [unsupported].
final class DropPlan {
  const DropPlan._({
    required this.media,
    required this.packages,
    required this.themes,
    required this.themeArchives,
    required this.image,
    required this.subtitles,
    required this.storyboard,
    required this.skippedAssets,
    required this.unsupported,
  });

  /// Sorts [files] by their extensions.
  factory DropPlan.of(List<PickedFile> files) {
    final media = <PickedFile>[];
    final packages = <PickedFile>[];
    final themes = <PickedFile>[];
    final themeArchives = <PickedFile>[];
    final images = <PickedFile>[];
    final subtitles = <PickedFile>[];
    final storyboards = <PickedFile>[];
    final unsupported = <PickedFile>[];
    for (final file in files) {
      final name = file.name.toLowerCase();
      if (name.endsWith(ThemePackage.jsonExtension)) {
        themes.add(file);
      } else if (name.endsWith(ThemePackage.zipExtension)) {
        themeArchives.add(file);
      } else if (name.endsWith(TxzPackage.fileExtension)) {
        packages.add(file);
      } else {
        switch (MediaKind.of(name)) {
          case MediaKind.audio:
          case MediaKind.video:
            media.add(file);
          case MediaKind.image:
            images.add(file);
          case MediaKind.subtitles:
            subtitles.add(file);
          case MediaKind.storyboard:
            storyboards.add(file);
          case MediaKind.other:
            unsupported.add(file);
        }
      }
    }
    final hasSongs = media.isNotEmpty || packages.isNotEmpty;
    final image = hasSongs ? null : images.firstOrNull;
    final subtitle = hasSongs ? null : subtitles.firstOrNull;
    final storyboard = hasSongs ? null : storyboards.firstOrNull;
    final used = [image, subtitle, storyboard].nonNulls.length;
    return DropPlan._(
      media: media,
      packages: packages,
      themes: themes,
      themeArchives: themeArchives,
      image: image,
      subtitles: subtitle,
      storyboard: storyboard,
      skippedAssets:
          images.length + subtitles.length + storyboards.length - used,
      unsupported: unsupported,
    );
  }

  /// Audio and video files, each becoming a song.
  final List<PickedFile> media;

  /// Song packages (`.txz`), each becoming a song.
  final List<PickedFile> packages;

  /// Theme files (`.theme.json`).
  final List<PickedFile> themes;

  /// Theme archives (`.theme.zip`).
  final List<PickedFile> themeArchives;

  /// The image that becomes the current song's background, the first one
  /// dropped.
  final PickedFile? image;

  /// The subtitle file that becomes the current song's subtitles, the first
  /// one dropped.
  final PickedFile? subtitles;

  /// The storyboard that becomes the current song's storyboard, the first
  /// one dropped.
  final PickedFile? storyboard;

  /// How many images, subtitle files and storyboards are left unused: the
  /// ones after the first of their kind, and all of them in a drop that
  /// also holds songs.
  final int skippedAssets;

  /// Files that are none of the above.
  final List<PickedFile> unsupported;

  /// Whether the drop creates songs.
  bool get hasSongs => media.isNotEmpty || packages.isNotEmpty;

  /// Whether the drop changes the current song.
  bool get hasAssets =>
      image != null || subtitles != null || storyboard != null;

  /// How many song assets are used: one per kind that was dropped.
  int get assetCount =>
      (image == null ? 0 : 1) +
      (subtitles == null ? 0 : 1) +
      (storyboard == null ? 0 : 1);

  /// Whether nothing in the drop can be imported.
  bool get isEmpty =>
      !hasSongs && !hasAssets && themes.isEmpty && themeArchives.isEmpty;
}

/// Where a drop import stands, for the progress overlay.
final class DropProgress {
  /// Creates a progress state.
  const DropProgress({
    required this.message,
    required this.done,
    required this.total,
  });

  /// What is being imported, such as `Importing Song.mp3...`.
  final String message;

  /// Files finished.
  final int done;

  /// Files to import.
  final int total;
}

/// A theme a drop installed, with what it lost.
final class DroppedTheme {
  /// Creates the entry.
  const DroppedTheme(this.label, this.report);

  /// The theme's display name.
  final String label;

  /// What the import couldn't keep.
  final ThemeImportReport report;
}

/// What [DropImporter.run] did.
final class DropReport {
  /// Songs created from media files and packages, in drop order.
  final songs = <Song>[];

  /// A sentence for each file that failed to import.
  final failures = <String>[];

  /// The themes installed, the last of them now active.
  final themes = <DroppedTheme>[];

  /// The files applied to the current song: [what] is `background`,
  /// `subtitles` or `storyboard`.
  final appliedAssets = <({String what, String file})>[];

  /// Whether the drop held song assets but no song was playing or chosen.
  bool needsSong = false;

  /// Whether songs and assets were left out because the library is
  /// read-only.
  bool isReadOnly = false;
}

/// Imports what the user drops onto the window or chooses in the import
/// panel (`IMP-01`, `IMP-03`, `IMP-05`, `IMP-09`): songs, song packages,
/// assets for the current song and themes.
final class DropImporter {
  /// Creates an importer.
  ///
  /// [currentSong] says which song assets go to. [onSubtitlesChanged] and
  /// [onStoryboardChanged] run after the song's subtitles or storyboard
  /// changed, so the player reloads them.
  /// Theme archives are only imported when [canImportThemeArchives].
  const DropImporter({
    required this.currentSong,
    this.onSubtitlesChanged,
    this.onStoryboardChanged,
    this.canImportThemeArchives = true,
  });

  /// The song that images, subtitles and storyboards are added to, or `null`
  /// when none is playing or chosen.
  final Song? Function() currentSong;

  /// Called after the current song got new subtitles.
  final void Function()? onSubtitlesChanged;

  /// Called after the current song got a new storyboard.
  final void Function()? onStoryboardChanged;

  /// Whether `.theme.zip` archives are imported (desktop only, `IMP-09`).
  final bool canImportThemeArchives;

  /// Imports every file in [plan] one after another and returns what
  /// happened. A file that fails is reported and the others still import.
  /// [onProgress] gets a state before each file.
  Future<DropReport> run(
    DropPlan plan, {
    void Function(DropProgress progress)? onProgress,
  }) async {
    final report = DropReport();
    final isReadOnly = SongLibrary.isReadOnly;
    final song = plan.hasAssets && !isReadOnly ? currentSong() : null;
    report.isReadOnly = isReadOnly && (plan.hasSongs || plan.hasAssets);
    report.needsSong = plan.hasAssets && !isReadOnly && song == null;

    final themeSteps = plan.themes.length + plan.themeArchives.length;
    final songSteps = isReadOnly ? 0 : plan.media.length + plan.packages.length;
    final assetSteps = song == null ? 0 : plan.assetCount;
    final steps = _Steps(songSteps + assetSteps + themeSteps, onProgress);

    if (!isReadOnly) {
      for (final file in plan.media) {
        steps.begin("Importing ${file.name}...");
        try {
          _collect(report, (await SongLibrary.importMedia([file])).single);
        } on Object catch (error) {
          report.failures.add("Couldn't import ${file.name}: ${_why(error)}");
        }
      }
      for (final file in plan.packages) {
        steps.begin("Importing song package ${file.name}...");
        try {
          _collect(report, await SongLibrary.importPackage(file));
        } on Object catch (error) {
          report.failures.add("Couldn't import ${file.name}: ${_why(error)}");
        }
      }
    }
    if (song != null) await _applyAssets(plan, song, report, steps);

    for (final file in plan.themes) {
      steps.begin("Importing theme ${file.name}...");
      await _importTheme(file, report, isArchive: false);
    }
    for (final file in plan.themeArchives) {
      steps.begin("Importing theme archive ${file.name}...");
      await _importTheme(file, report, isArchive: true);
    }
    steps.begin("Done");
    return report;
  }

  /// What went wrong, as a sentence: a [ToxenException]'s own message.
  static String _why(Object error) =>
      error is ToxenException ? error.message : "$error";

  void _collect(DropReport report, Result<Song> result) {
    switch (result) {
      case Success(:final data):
        report.songs.add(data);
      case Failure(:final message):
        report.failures.add(message);
    }
  }

  Future<void> _applyAssets(
    DropPlan plan,
    Song song,
    DropReport report,
    _Steps steps,
  ) async {
    Future<void> apply(
      PickedFile? file,
      String what,
      String? Function() read,
      void Function(String? name) assign,
      void Function()? changed,
    ) async {
      if (file == null) return;
      steps.begin("Adding ${file.name} to ${song.displayName}...");
      final previous = read();
      try {
        assign(await _storeAsset(song, file));
        await SongLibrary.saveSong(song);
        report.appliedAssets.add((what: what, file: file.name));
        changed?.call();
      } on Object catch (error) {
        // Not saved, so the song keeps the file it had
        assign(previous);
        report.failures.add(
          "Couldn't use ${file.name} as the $what: ${_why(error)}",
        );
      }
    }

    await apply(
      plan.image,
      "background",
      () => song.paths.background,
      (name) => song.paths.background = name,
      null,
    );
    await apply(
      plan.subtitles,
      "subtitles",
      () => song.paths.subtitles,
      (name) => song.paths.subtitles = name,
      onSubtitlesChanged,
    );
    await apply(
      plan.storyboard,
      "storyboard",
      () => song.paths.storyboard,
      (name) => song.paths.storyboard = name,
      onStoryboardChanged,
    );
  }

  /// Copies [file] into [song]'s folder under a free name, so a dropped
  /// `cover.png` never replaces another image (Toxen3 renames the same
  /// way), and returns that name.
  Future<String> _storeAsset(Song song, PickedFile file) async {
    final storage = song.storage;
    if (storage == null) {
      throw SongStorageException(
        "The song \"${song.displayName}\" isn't part of a library, so its "
        "files can't be added to.",
      );
    }
    final path = file.path;
    if (path != null) {
      return SongFileNames.copyDiskFile(storage, song, file.name, path);
    }
    return SongFileNames.writeBytes(
      storage,
      song,
      file.name,
      await file.readBytes(),
    );
  }

  Future<void> _importTheme(
    PickedFile file,
    DropReport report, {
    required bool isArchive,
  }) async {
    if (isArchive && !canImportThemeArchives) {
      report.failures.add(
        "Importing .theme.zip archives is only available on the desktop "
        "version. Import a .theme.json instead.",
      );
      return;
    }
    try {
      final bytes = await file.readBytes();
      final imported = isArchive
          ? ThemePackage.readZip(bytes)
          : ThemePackage.readJson(decodeUtf8WithoutBom(bytes));
      await Themes.save(imported.theme, images: imported.images);
      Themes.setActive(imported.theme);
      report.themes.add(DroppedTheme(imported.theme.label, imported.report));
    } on Object catch (error) {
      report.failures.add("Couldn't import ${file.name}: ${_why(error)}");
    }
  }
}

/// Counts the steps of a run and reports them.
final class _Steps {
  _Steps(this.total, this._onProgress);

  final int total;
  final void Function(DropProgress progress)? _onProgress;
  int _done = 0;
  bool _hasBegun = false;

  /// Starts the next step: the one before it is finished.
  void begin(String message) {
    if (_hasBegun && _done < total) _done++;
    _hasBegun = true;
    _onProgress?.call(
      DropProgress(message: message, done: _done, total: total),
    );
  }
}
