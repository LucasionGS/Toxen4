// Loads a library through SongLibrary and prints what it found and repaired.
//
// Build:  flutter build linux -t tool/library_check/library_check.dart
// Run from the repository root, on the scratch copy from tool/toxen3_copy.sh:
//   env -u XDG_RUNTIME_DIR HOME=$PWD/build/fakehome \
//     XDG_DATA_HOME=$PWD/build/fakehome/.local/share \
//     XDG_CONFIG_HOME=$PWD/build/fakehome/.config \
//     XDG_CACHE_HOME=$PWD/build/fakehome/.cache \
//     xvfb-run -a build/linux/x64/release/bundle/toxen \
//     [--library <folder>] [--dry] [--repaired <count>]
//
// Prints the repairs a read-only listing finds, then the report of a load
// that saves them, then the report of a second load, which must find none.
// With --dry only the listing and a non-persisting load run. The tool refuses
// to run when HOME or the library resolve outside <repo>/build, because a
// load rewrites repaired info.json files.
import "dart:async";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_info_repair.dart";

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  var code = 1;
  try {
    code = await _run(args);
  } on Object catch (error, stack) {
    stderr.writeln("library_check failed: $error\n$stack");
  }
  await stdout.flush();
  exit(code);
}

Future<int> _run(List<String> args) async {
  final options = _Options.parse(args);
  final build = Directory("build").resolveSymbolicLinksSync();
  final home = Platform.environment["HOME"] ?? "";
  final library = options.library ?? p.join(home, "Music", "ToxenMusic");
  for (final (label, path) in [("HOME", home), ("library", library)]) {
    if (!Directory(path).existsSync()) {
      stderr.writeln("The $label folder \"$path\" doesn't exist.");
      return 2;
    }
    final resolved = Directory(path).resolveSymbolicLinksSync();
    if (!p.isWithin(build, resolved)) {
      stderr.writeln(
        "Refusing to run: the $label folder resolves to $resolved, outside "
        "$build. Use the copy from tool/toxen3_copy.sh.",
      );
      return 2;
    }
  }
  _out("Library: $library");

  final storage = LocalSongStorage(library);
  final watch = Stopwatch()..start();
  final listing = await storage.listSongs();
  final listMs = watch.elapsedMilliseconds;
  final counts = <SongInfoRepair, int>{};
  var needRepair = 0;
  for (final listed in listing.songs) {
    if (listed.repairs.isNotEmpty) needRepair++;
    for (final repair in listed.repairs) {
      counts[repair] = (counts[repair] ?? 0) + 1;
    }
  }
  _out(
    "Listing (no writes): ${listing.songs.length} songs, "
    "${listing.skipped.length} skipped, $needRepair need repairs, "
    "$listMs ms",
  );
  for (final repair in SongInfoRepair.values) {
    _out("  ${repair.name}: ${counts[repair] ?? 0}");
  }
  var shown = 0;
  for (final listed in listing.songs) {
    if (listed.repairs.isEmpty || shown >= options.repairedShown) continue;
    shown++;
    _out(
      "  e.g. ${listed.folderName}: "
      "${listed.repairs.map((r) => r.name).join(", ")}",
    );
  }

  if (options.dry) {
    _printReport("Load without saving", await _timedLoad(storage, false));
    return 0;
  }
  _printReport("First load (saves repairs)", await _timedLoad(storage, true));
  _printReport("Second load", await _timedLoad(storage, true));
  return 0;
}

Future<(LibraryLoadReport, int)> _timedLoad(
  LocalSongStorage storage,
  bool persist,
) async {
  final watch = Stopwatch()..start();
  final report = await SongLibrary.load(storage, persistRepairs: persist);
  return (report, watch.elapsedMilliseconds);
}

void _printReport(String title, (LibraryLoadReport, int) result) {
  final (report, ms) = result;
  final inPlaylists = {
    for (final playlist in Playlists.all) ...playlist.songList,
  };
  final missing = inPlaylists
      .where((uid) => SongLibrary.getSong(uid) == null)
      .length;
  _out("$title: $ms ms");
  _out("  songs: ${report.songCount}");
  _out("  skipped folders: ${report.skipped.length}");
  for (final skipped in report.skipped.take(10)) {
    _out("    ${skipped.folderName}: ${skipped.reason}");
  }
  _out("  missing media: ${report.missingMedia.length}");
  for (final song in report.missingMedia.take(10)) {
    _out("    ${song.paths.dirname}");
  }
  _out("  reassigned uids: ${report.reassigned.length}");
  for (final change in report.reassigned.take(10)) {
    _out("    ${change.folderName}: ${change.oldUid} -> ${change.newUid}");
  }
  _out("  repaired infos: ${report.repairedCount}");
  _out("  failed saves: ${report.saveFailures.length}");
  for (final failure in report.saveFailures.take(10)) {
    _out("    ${failure.folderName}: ${failure.reason}");
  }
  _out(
    "  playlists: ${Playlists.all.length}, "
    "${inPlaylists.length} distinct uids, $missing not in the library",
  );
  final problem = report.playlistsProblem;
  if (problem != null) _out("  playlists problem: $problem");
}

void _out(String line) => stdout.writeln(line);

final class _Options {
  const _Options({this.library, this.dry = false, this.repairedShown = 5});

  factory _Options.parse(List<String> args) {
    String? library;
    var dry = false;
    var shown = 5;
    for (var i = 0; i < args.length; i++) {
      switch (args[i]) {
        case "--library":
          library = args[++i];
        case "--dry":
          dry = true;
        case "--repaired":
          shown = int.parse(args[++i]);
        default:
          throw ArgumentError("Unknown argument: ${args[i]}");
      }
    }
    return _Options(library: library, dry: dry, repairedShown: shown);
  }

  final String? library;
  final bool dry;
  final int repairedShown;
}
