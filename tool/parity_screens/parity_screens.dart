// Toxen4's side of the Phase 4 parity screenshots: renders each screen of
// `tool/fixtures/parity_screens.json` and writes
// `docs/parity-screens/phase4/<id>-toxen4.png`.
//
// Build: flutter build linux -t tool/parity_screens/parity_screens.dart
// Run:   tool/parity_screens/capture.sh [ids] (fixture library, scratch home,
//        silent ALSA device, Xvfb), or the bundle directly from the
//        repository root: toxen [--screens a-player,d-music] [--out DIR]
//
// Everything it writes is under build/parity_screens/ (a copy of the fixture
// library and the app data) and the output folder, and it refuses to run
// when HOME isn't inside build/. Nothing plays: the engine is
// [SilentAudioEngine]. The frame clock only moves while a screen settles, so
// animations stand at the same point in every run.
import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_controller.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/settings_resolver.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/statistics.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/theme/themes.dart";
import "package:toxen/visualizers/visualizer_registry.dart";

import "parity_root.dart";
import "parity_screen.dart";
import "screen_catalog.dart";
import "screens/conflicts_friends_screens.dart";
import "silent_audio_engine.dart";

/// Where the screens and the fixtures are, relative to the repository root.
const _screensJson = "tool/fixtures/parity_screens.json";
const _spectrumJson = "tool/fixtures/fixed_spectrum.json";
const _pristineLibrary = "build/parity_screens/fixtures/library";
const _workFolder = "build/parity_screens";
const _defaultOut = "docs/parity-screens/phase4";

/// One frame of the parity clock (60 fps).
const _frame = Duration(microseconds: 16667);

Future<void> main(List<String> args) async {
  final binding = ParityBinding.ensureInitialized();
  var code = 1;
  try {
    code = await _run(binding, _parseArgs(args));
  } on Object catch (error, stack) {
    stderr.writeln("parity_screens failed: $error\n$stack");
  }
  await stdout.flush();
  await stderr.flush();
  exit(code);
}

final class _Options {
  const _Options({this.only, this.out = _defaultOut});

  final Set<String>? only;
  final String out;
}

_Options _parseArgs(List<String> args) {
  Set<String>? only;
  var out = Platform.environment["PARITY_OUT"] ?? _defaultOut;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    String value() {
      if (i + 1 >= args.length) {
        throw FormatException("$arg needs a value.");
      }
      return args[++i];
    }

    switch (arg) {
      case "--screens":
        only = {
          for (final id in value().split(","))
            if (id.trim().isNotEmpty) id.trim(),
        };
      case "--out":
        out = value();
      default:
        throw FormatException(
          "Unknown argument $arg. Use --screens id,id and --out DIR.",
        );
    }
  }
  return _Options(only: only, out: out);
}

Future<int> _run(ParityBinding binding, _Options options) async {
  if (!File(_screensJson).existsSync()) {
    throw StateError(
      "Run this from the repository root: $_screensJson wasn't found in "
      "${Directory.current.path}.",
    );
  }
  _checkScratchHome();
  final screens = await ScreenCatalog.load(_screensJson, only: options.only);

  final work = p.absolute(_workFolder);
  final library = p.join(work, "library");
  final appData = p.join(work, "appdata");
  await _copyPristineLibrary(library);
  final appDataDir = Directory(appData);
  if (await appDataDir.exists()) await appDataDir.delete(recursive: true);
  await appDataDir.create(recursive: true);

  final appFolder = IoFolderAccess(appData);
  await Settings.load(appFolder, defaultLibraryDirectory: library);
  await Statistics.load(appFolder);
  Settings.setRaw("libraryDirectory", library);
  Settings.setRaw("lastShownChangeNotesVersion", await _appVersion());
  final report = await SongLibrary.load(LocalSongStorage(library));
  stdout.writeln("Fixture library: ${report.songCount} songs.");

  final platform = ToxenPlatform.create();
  await platform.init();
  final runner = _Runner(
    binding: binding,
    platform: platform,
    spectrum: await _loadSpectrum(),
    baseline: Map.of(Settings.data),
  );
  SettingsResolver.configure(
    SettingsResolverEnvironment(
      context: () => SettingsResolverContext(
        song: runner.active?.player.current,
        playlist: Playlists.active,
        storyboard: runner.active?.storyboard.overrides,
      ),
      global: Settings.valueOrDefault,
      optionDefault: visualizerOptionDefault,
      // No themes are loaded in the fresh app data, so this is `#ffffff`
      defaultColor: () => Themes.defaultVisualizerColor,
      backgroundColor: () =>
          runner.active?.background.palette.value?.vibrant?.hex,
    ),
  );
  runApp(_ParityHost(runner: runner));
  await binding.endOfFrame;

  await Directory(options.out).create(recursive: true);
  var failed = 0;
  for (final screen in screens) {
    final file = p.join(options.out, "${screen.spec.id}-toxen4.png");
    try {
      await runner.capture(screen, file);
      final pending = screen.isPending
          ? " (pending ${screen.spec.owner}: no setup yet)"
          : "";
      stdout.writeln("$file$pending");
    } on Object catch (error, stack) {
      failed++;
      stderr.writeln("${screen.spec.id} failed: $error\n$stack");
    }
  }
  await runner.dispose();
  return failed == 0 ? 0 : 1;
}

/// Stops unless `HOME` and the XDG folders point inside `build/`, so nothing
/// can reach the real Toxen data or library.
void _checkScratchHome() {
  final build = p.absolute("build");
  final env = Platform.environment;
  for (final name in [
    "HOME",
    "XDG_DATA_HOME",
    "XDG_CONFIG_HOME",
    "XDG_CACHE_HOME",
  ]) {
    final value = env[name];
    if (name == "HOME" && value == null) {
      throw StateError("HOME isn't set. Run through capture.sh.");
    }
    if (value != null && !p.isWithin(build, p.absolute(value))) {
      throw StateError(
        "Refusing to run with $name=$value: it must be inside $build. Run "
        "through tool/parity_screens/capture.sh, which sets the scratch home.",
      );
    }
  }
}

Future<void> _copyPristineLibrary(String target) async {
  final source = Directory(_pristineLibrary);
  if (!await source.exists()) {
    throw StateError(
      "The fixture library isn't generated. Run: deno run -A --config "
      "tool/toxen3_reference/deno.json "
      "tool/toxen3_reference/fixture_library.ts",
    );
  }
  final targetDir = Directory(target);
  if (await targetDir.exists()) await targetDir.delete(recursive: true);
  await for (final entity in source.list(recursive: true)) {
    final relative = p.relative(entity.path, from: source.path);
    final destination = p.join(target, relative);
    if (entity is Directory) {
      await Directory(destination).create(recursive: true);
    } else if (entity is File) {
      await Directory(p.dirname(destination)).create(recursive: true);
      await entity.copy(destination);
    }
  }
}

Future<Uint8List> _loadSpectrum() async {
  final json = jsonDecode(
    await File(_spectrumJson).readAsString(),
  ) as Map<String, dynamic>;
  final values = (json["spectrum"] as List<dynamic>).cast<num>();
  return Uint8List.fromList([for (final value in values) value.toInt()]);
}

/// The version in `pubspec.yaml`, without the build number.
Future<String> _appVersion() async {
  final pubspec = await File("pubspec.yaml").readAsString();
  // Example: version: 0.4.0+1
  final match = RegExp(
    r"^version:\s*([^\s+]+)",
    multiLine: true,
  ).firstMatch(pubspec);
  return match?.group(1) ?? "";
}

/// A binding whose frame clock only moves in [advance].
///
/// Frames the engine produces on its own get the same timestamp as the last
/// one, so animations stand still between [ParityContext.settle] calls and
/// a screen's capture doesn't depend on how long file reads took.
final class ParityBinding extends WidgetsFlutterBinding {
  ParityBinding._();

  static ParityBinding? _instance;

  /// Returns the binding, creating it on the first call.
  static ParityBinding ensureInitialized() => _instance ??= ParityBinding._();

  Duration _clock = Duration.zero;

  /// Moves the frame clock forward by [by].
  void advance(Duration by) => _clock += by;

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    super.handleBeginFrame(rawTimeStamp == null ? null : _clock);
  }
}

/// Owns the services of the screen being captured and drives it.
final class _Runner implements ParityContext {
  _Runner({
    required this.binding,
    required this.platform,
    required this.spectrum,
    required this.baseline,
  });

  final ParityBinding binding;
  final ToxenPlatform platform;
  final Uint8List spectrum;

  /// The settings every screen starts from.
  final Map<String, Object?> baseline;

  /// What [_ParityHost] shows: a screen's spec and services.
  final current = ValueNotifier<(ParityScreenSpec, ToxenServices)?>(null);

  final boundaryKey = GlobalKey();

  /// The services of the screen being captured, or `null` between runs.
  ToxenServices? get active => current.value?.$2;

  @override
  ToxenServices get services =>
      active ?? (throw StateError("No screen is being captured."));

  @override
  BuildContext get context {
    BuildContext? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget is ToxenShell) {
        found = element;
        return;
      }
      element.visitChildren(visit);
    }

    binding.rootElement?.visitChildren(visit);
    return found ??
        (throw StateError("ToxenShell isn't mounted, so there's no context."));
  }

  @override
  void setSetting(String key, Object? value) => Settings.setRaw(key, value);

  @override
  Future<void> playFixture(
    String uid, {
    Duration position = Duration.zero,
  }) async {
    final song = SongLibrary.getSong(uid);
    if (song == null) {
      throw StateError(
        "Fixture song $uid isn't in the library. The uids are in "
        "tool/toxen3_reference/fixture_library.ts.",
      );
    }
    final player = services.player;
    await player.playSong(song);
    await player.seek(position);
    // The player reads the position on a timer; let it pick up the seek
    await Future<void>.delayed(MusicPlayerController.positionInterval * 2);
  }

  @override
  Future<void> settle({Duration timeout = const Duration(seconds: 3)}) async {
    final frames = timeout.inMicroseconds ~/ _frame.inMicroseconds;
    var quiet = 0;
    for (var i = 0; i < frames && quiet < 3; i++) {
      // File reads and image decodes finish in real time, not frame time
      await Future<void>.delayed(const Duration(milliseconds: 4));
      binding.advance(_frame);
      binding.scheduleFrame();
      await binding.endOfFrame;
      final busy =
          binding.transientCallbackCount > 0 ||
          binding.hasScheduledFrame ||
          PaintingBinding.instance.imageCache.pendingImageCount > 0;
      quiet = busy ? 0 : quiet + 1;
    }
  }

  /// Renders [screen] from a fresh start and writes it to [file].
  Future<void> capture(ParityScreen screen, String file) async {
    final spec = screen.spec;
    Settings.replaceAll(baseline);
    spec.settings.forEach(Settings.setRaw);
    Playlists.setActive(null);
    Notify.dismissAll();
    await leaveWindowModes(platform);

    final previous = active;
    current.value = (spec, await _createServices());
    await settle();
    await _disposeServices(previous);
    // No modal, pushed page or open editor of an earlier screen survives
    // into this one
    _resetOverlays();
    await settle();

    final play = spec.play;
    if (play != null) await playFixture(play.uid, position: play.position);
    await screen.setUp?.call(this);
    await settle();

    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(file).writeAsBytes(png!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  }

  void _resetOverlays() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Static, so it outlives the services of the screen that opened it
    StoryboardEditorController.active.value = null;
  }

  Future<ToxenServices> _createServices() async {
    final engine = SilentAudioEngine(spectrum);
    await engine.init();
    final player = MusicPlayerController(
      engine: engine,
      mediaTools: const NoMediaTools(),
    );
    await player.init();
    return ToxenServices.create(
      platform: platform,
      player: player,
      importer: Toxen3Importer(platform),
      // An in-memory server, so no screen reaches a real one
      server: ParityCloud.createServices(),
    );
  }

  Future<void> _disposeServices(ToxenServices? services) async {
    if (services == null) return;
    services.dispose();
    services.player.dispose();
    await services.player.engine.dispose();
  }

  /// Frees the last screen's services.
  Future<void> dispose() async {
    final last = active;
    current.value = null;
    await binding.endOfFrame;
    await _disposeServices(last);
  }
}

/// Lays the current screen out at its spec size, top-left, whatever the
/// window size, inside the boundary that is captured.
class _ParityHost extends StatelessWidget {
  const _ParityHost({required this.runner});

  final _Runner runner;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: runner.current,
      builder: (context, value, _) {
        if (value == null) return const ColoredBox(color: Color(0xFF000000));
        final (spec, services) = value;
        return ColoredBox(
          color: const Color(0xFF000000),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: spec.size.width,
            maxWidth: spec.size.width,
            minHeight: spec.size.height,
            maxHeight: spec.size.height,
            child: RepaintBoundary(
              key: runner.boundaryKey,
              child: MediaQuery(
                data: MediaQueryData(
                  size: spec.size,
                  padding: spec.insets,
                  viewPadding: spec.insets,
                  displayFeatures: spec.displayFeatures,
                ),
                child: KeyedSubtree(
                  key: ValueKey(spec.id),
                  child: buildParityRoot(services, spec),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
