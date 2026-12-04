// Runs the Toxen3 import against the scratch copy from tool/toxen3_copy.sh and
// prints every count next to the same count taken from the folders.
//
// Build:  flutter build linux -t tool/import_check/import_check.dart
// Run from the repository root:
//   env -u XDG_RUNTIME_DIR HOME=$PWD/build/fakehome \
//     XDG_DATA_HOME=$PWD/build/fakehome/.local/share \
//     XDG_CONFIG_HOME=$PWD/build/fakehome/.config \
//     XDG_CACHE_HOME=$PWD/build/fakehome/.cache \
//     xvfb-run -a build/linux/x64/release/bundle/toxen [--apply]
//
// Without --apply only the dry run happens. With --apply the tool then
// applies the plan and runs the dry run a second time, which must find no
// repairs and no playlist settings to move. The tool refuses to run when
// HOME, the Toxen3 data, the library or Toxen's own data folder resolve
// outside <repo>/build, because an apply writes settings, themes, statistics
// and repaired info.json files.
import "dart:convert";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/settings.dart";

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  var code = 1;
  try {
    code = await _run(args);
  } on Object catch (error, stack) {
    stderr.writeln("import_check failed: $error\n$stack");
  }
  await stdout.flush();
  exit(code);
}

Future<int> _run(List<String> args) async {
  final apply = args.contains("--apply");
  final platform = ToxenPlatform.create();
  await platform.init();
  final importer = Toxen3Importer(platform);

  final dataFolder = await importer.locate();
  if (dataFolder == null) {
    stderr.writeln("No .toxenData3 folder under HOME. Run toxen3_copy.sh.");
    return 2;
  }
  final refusal = _refuseOutsideBuild({
    "HOME": Platform.environment["HOME"] ?? "",
    "Toxen3 data": dataFolder,
  });
  if (refusal != null) {
    stderr.writeln(refusal);
    return 2;
  }
  final appDataPath = p.normalize(p.absolute(platform.appData.path));
  if (!p.isWithin(Directory("build").resolveSymbolicLinksSync(), appDataPath)) {
    stderr.writeln(
      "Refusing to run: Toxen's data folder $appDataPath is outside build/. "
      "Set XDG_DATA_HOME below the scratch home.",
    );
    return 2;
  }
  Directory(appDataPath).createSync(recursive: true);
  await Settings.load(
    platform.appData,
    defaultLibraryDirectory: platform.defaultLibraryFolder,
  );
  await platform.mediaTools.findFfmpeg();

  _out("Toxen3 data: $dataFolder");
  _out("Toxen data:  ${platform.appData.path}");

  final first = await importer.dryRun(dataFolder);
  final library = first.report.libraryFolder;
  if (library != null) {
    final libraryRefusal = _refuseOutsideBuild({"library": library});
    if (libraryRefusal != null) {
      stderr.writeln(libraryRefusal);
      return 2;
    }
  }
  final folders = await _countFolders(dataFolder, library);

  final reports = <(String, ImportReport)>[("dry run", first.report)];
  if (apply) {
    final applied = await importer.apply(
      first,
      onStep: (step) => _out("Applying: $step"),
    );
    reports.add(("applied", applied));
    final second = await importer.dryRun(dataFolder);
    reports.add(("dry run 2", second.report));
  }
  _printTable(reports, folders);
  _printProblems(reports.last.$2);
  if (apply) await _printWrittenFiles(platform.appData.path);
  return 0;
}

/// A message when any of [paths] resolves outside `<repo>/build`, else `null`.
String? _refuseOutsideBuild(Map<String, String> paths) {
  final build = Directory("build").resolveSymbolicLinksSync();
  for (final entry in paths.entries) {
    if (!Directory(entry.value).existsSync()) {
      return "The ${entry.key} folder \"${entry.value}\" doesn't exist.";
    }
    final resolved = Directory(entry.value).resolveSymbolicLinksSync();
    if (!p.isWithin(build, resolved)) {
      return "Refusing to run: the ${entry.key} folder resolves to "
          "$resolved, outside $build. Use the copy from "
          "tool/toxen3_copy.sh.";
    }
  }
  return null;
}

/// The counts a person would get from `find` and `jq`.
Future<Map<String, int>> _countFolders(String data, String? library) async {
  var songFolders = 0;
  var playlists = 0;
  if (library != null) {
    for (final entity in Directory(library).listSync(followLinks: false)) {
      if (entity is Directory && !p.basename(entity.path).startsWith(".")) {
        songFolders++;
      }
    }
    final file = File(p.join(library, "playlists.json"));
    if (file.existsSync()) {
      playlists = (jsonDecode(file.readAsStringSync()) as List).length;
    }
  }
  var themes = 0;
  final themeFolder = Directory(p.join(data, "themes"));
  if (themeFolder.existsSync()) {
    final names = <String>{};
    for (final entity in themeFolder.listSync(followLinks: false)) {
      final name = p.basename(entity.path);
      if (entity is Directory &&
          File(p.join(entity.path, "theme.json")).existsSync()) {
        names.add(name);
      } else if (entity is File && name.endsWith(".theme.json")) {
        names.add(name.substring(0, name.length - ".theme.json".length));
      }
    }
    themes = names.length;
  }
  var extensions = 0;
  final extensionFolder = Directory(p.join(data, "extensions"));
  if (extensionFolder.existsSync()) {
    for (final entity in extensionFolder.listSync(followLinks: false)) {
      if (entity is Directory &&
          !p.basename(entity.path).startsWith(".") &&
          File(p.join(entity.path, "extension.json")).existsSync()) {
        extensions++;
      }
    }
  }
  return {
    "Song folders": songFolders,
    "Playlists": playlists,
    "Themes": themes,
    "Extensions": extensions,
  };
}

void _printTable(
  List<(String, ImportReport)> reports,
  Map<String, int> folder,
) {
  final header = ["Count", "folder", for (final (name, _) in reports) name];
  final rows = <List<String>>[
    for (final (label, value) in [
      ("Song folders", (ImportReport r) => r.songFolderCount),
      ("Songs", (ImportReport r) => r.songCount),
      ("Songs repaired", (ImportReport r) => r.repairedSongCount),
      ("Playlists", (ImportReport r) => r.playlistCount),
      (
        "Playlist settings remapped",
        (ImportReport r) => r.remappedPlaylistSettingsCount,
      ),
      ("Themes", (ImportReport r) => r.themeCount),
      ("Extensions", (ImportReport r) => r.extensionCount),
    ])
      [
        label,
        "${folder[label] ?? "-"}",
        for (final (_, report) in reports) "${value(report)}",
      ],
    [
      "Settings found",
      "-",
      for (final (_, report) in reports) "${report.hasSettings}",
    ],
    [
      "Statistics found",
      "-",
      for (final (_, report) in reports) "${report.hasStatistics}",
    ],
    [
      "Problems",
      "-",
      for (final (_, report) in reports) "${report.problems.length}",
    ],
  ];
  final widths = [
    for (var column = 0; column < header.length; column++)
      [
        header,
        ...rows,
      ].map((row) => row[column].length).reduce((a, b) => a > b ? a : b),
  ];
  String line(List<String> cells) =>
      [for (var i = 0; i < cells.length; i++) cells[i].padRight(widths[i])]
          .join("  ");
  _out("");
  _out(line(header));
  for (final row in rows) {
    _out(line(row));
  }
  _out("Migrations: ${reports.first.$2.settingsMigrations}");
}

void _printProblems(ImportReport report) {
  _out("");
  _out("Problems of the last report by kind:");
  for (final kind in ImportProblemKind.values) {
    final problems = report.problemsOf(kind).toList();
    if (problems.isEmpty) continue;
    _out("  ${kind.name}: ${problems.length}");
    for (final problem in problems.take(2)) {
      _out("    ${problem.subject}: ${problem.message}");
    }
  }
}

Future<void> _printWrittenFiles(String appData) async {
  _out("");
  _out("Files in the Toxen data folder:");
  final root = Directory(appData);
  final paths = [
    for (final entity in root.listSync(recursive: true, followLinks: false))
      if (entity is File) p.relative(entity.path, from: appData),
  ]..sort();
  for (final path in paths.take(30)) {
    _out("  $path");
  }
  if (paths.length > 30) _out("  and ${paths.length - 30} more");
}

void _out(String line) => stdout.writeln(line);
