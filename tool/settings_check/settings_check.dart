// Scripted round trip of the Settings panel: taps real controls in every tab
// and checks that `settings.json` holds the new keys, including the tab
// memory (`SET-76`).
//
//   flutter test tool/settings_check/settings_check.dart
//
// Nothing here touches a window, audio or the user's data: the panel runs in
// the test binding, the player uses the parity harness's silent engine, and
// the settings file lives in memory. The last file text is also written to
// `build/settings_check/settings.json` for a look.
import "dart:convert";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/settings_panel/settings_panel.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/theme/kit/toxen_slider.dart";
import "package:toxen/theme/toxen_theme_scope.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/desktop_window_controller.dart";
import "package:toxen/toxen/platform/discord_presence.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/no_discord_presence.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/no_update_platform.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/platform/update_platform.dart";
import "package:toxen/toxen/platform/window_controller.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/visualizers/visualizer_registry.dart";
import "package:toxen/visualizers/visualizer_style_option.dart";

import "../parity_screens/silent_audio_engine.dart";

/// The parts of [ToxenPlatform] the settings tabs read.
class _CheckPlatform implements ToxenPlatform {
  @override
  final WindowController window = DesktopWindowController();

  @override
  final FolderAccess appData = MemoryFolderAccess();

  @override
  bool get isDesktop => true;

  @override
  bool get isMobile => false;

  @override
  bool get isWeb => false;

  @override
  bool get canPickFolders => true;

  @override
  bool get canOpenFileManager => true;

  @override
  Stream<List<PickedFile>> get fileDrops => const Stream.empty();

  @override
  DiscordPresence get discordPresence => const NoDiscordPresence();

  @override
  UpdatePlatform get updates => const NoUpdatePlatform();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError("${invocation.memberName} isn't used here.");
}

void main() {
  testWidgets("settings round trip", (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 3200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final platform = _CheckPlatform();
    final appData = platform.appData as MemoryFolderAccess;
    await Settings.load(appData);
    final player = MusicPlayerController(
      engine: SilentAudioEngine(Uint8List(0)),
      mediaTools: const NoMediaTools(),
    );
    final services = ToxenServices.create(
      platform: platform,
      player: player,
      importer: Toxen3Importer(platform),
    );

    Future<void> mount() async {
      await tester.pumpWidget(
        MaterialApp(
          home: ToxenScope(
            services: services,
            child: const ToxenThemeScope(
              child: Material(child: SettingsPanel()),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> settle() async {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.pump();
      await tester.tap(finder.first);
      await settle();
    }

    Future<void> tapText(String text) => tap(find.text(text));

    /// Taps a slider's track at [fraction] of its width.
    Future<void> tapSlider(String title, double fraction) async {
      final slider = find.descendant(
        of: find.ancestor(
          of: find.text(title),
          matching: find.byType(ToxenSlider),
        ),
        matching: find.byType(Slider),
      );
      final rect = tester.getRect(slider.first);
      await tester.tapAt(
        Offset(rect.left + rect.width * fraction, rect.center.dy),
      );
      await settle();
    }

    Map<String, Object?> file() {
      final text = utf8.decode(appData.files["settings.json"] ?? Uint8List(0));
      return jsonDecode(text) as Map<String, Object?>;
    }

    var failures = 0;
    void check(String name, bool Function(Object? value) accepts) {
      final value = name.split(".").fold<Object?>(file(), (parent, part) {
        return parent is Map ? parent[part] : null;
      });
      final ok = accepts(value);
      if (!ok) failures++;
      // ignore: avoid_print
      print("${ok ? "ok  " : "FAIL"} $name = ${jsonEncode(value)}");
    }

    bool Function(Object?) equals(Object? expected) =>
        (value) => value == expected;
    bool Function(Object?) above(num limit) =>
        (value) => value is num && value > limit;

    await mount();
    expect(find.text("Change Music Folder"), findsOneWidget);
    expect(find.text("Open Music Folder"), findsOneWidget);

    // Sidepanel
    await tapText("Sidepanel");
    check("settingsTab", equals("sidepanel"));
    await tapText("Vertical Transition");
    check("panelVerticalTransition", equals(true));
    await tapSlider("Curve Strength", 0.9);
    check("songWheelIntensity", above(1.5));

    // Controls
    await tapText("Controls");
    check("settingsTab", equals("controls"));
    await tapText("Pause With Click");
    check("pauseWithClick", equals(false));

    // Window
    await tapText("Window");
    check("settingsTab", equals("window"));
    await tapText("Restore Window Size On Startup");
    check("restoreWindowSize", equals(true));

    // Visuals > Theme & Appearance
    await tapText("Visuals");
    check("settingsTab", equals("visuals"));
    await tapText("Enable Autogenerated Theme (Global)");
    check("autogeneratedTheme", equals(true));

    // Visuals > Background
    await tapText("Background");
    check("settingsVisualsTab", equals("background"));
    await tapSlider("Background Dim", 0.9);
    check("backgroundDim", above(80));
    await tapText("Dynamic Lighting");
    check("backgroundDynamicLighting", equals(false));
    await tapText("Shuffle default backgrounds");
    check("shuffleDefaultBackgrounds", equals(true));

    // Visuals > Audio Visualizer
    await tapText("Audio Visualizer");
    check("settingsVisualsTab", equals("visualizer"));
    await tapText("<Default>");
    await tapText("Orb");
    check("visualizerStyle", equals("orb"));
    final size = builtInVisualizer("orb")!.options
        .whereType<RangeStyleOption>();
    await tapSlider(
      size.firstWhere((option) => option.key == "size").name,
      0.9,
    );
    check("visualizerStyleOptions.orb.size", above(800));
    await tapText("<Default>");
    await tapText("Yes");
    check("visualizerStyleOptions.orb.opaque", equals(true));
    await tapSlider("Visualizer Intensity", 0.9);
    check("visualizerIntensity", above(1.7));
    await tapText("Normalize Visualizer");
    check("visualizerNormalize", equals(true));
    await tapSlider("Visualizer Size", 0.9);
    check("fftSize", above(8));
    await tapText("Rainbow Mode");
    check("visualizerRainbowMode", equals(true));
    await tapText("Visualizer Glow");
    check("visualizerGlow", equals(true));

    // Visuals > Visual Effects
    await tapText("Visual Effects");
    check("settingsVisualsTab", equals("effects"));
    await tapText("Star Rush Effect");
    check("starRushEffect", equals(true));
    await tapText("Rainfall Effect");
    check("rainfallEffect", equals(true));
    await tapSlider("Rainfall Speed", 0.9);
    check("rainfallSpeed", above(4));

    // Performance
    await tapText("Performance");
    check("settingsTab", equals("performance"));
    await tapText("Low Performance Mode");
    check("lowPerformanceMode", equals(true));
    await tapText("Enable Background Thumbnail Cache");
    check("enableThumbnailCache", equals(true));

    // Advanced
    await tapText("Advanced");
    check("settingsTab", equals("advanced"));
    await tapText("Show Advanced UI");
    check("showAdvancedSettings", equals(true));
    await tapText("Raw Audio Mode");
    check("rawAudioMode", equals(true));
    await tapText("Progress Bar: Show milliseconds");
    check("progressBarShowMs", equals(true));

    // Tab memory: a fresh panel opens on the last tab.
    await tester.pumpWidget(const SizedBox());
    await mount();
    expect(find.text("Advanced settings"), findsOneWidget);
    await tapText("Visuals");
    expect(find.text("Rainfall Speed"), findsOneWidget);

    final out = File("build/settings_check/settings.json");
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(appData.files["settings.json"]!);
    // ignore: avoid_print
    print(
      "${failures == 0 ? "All checks passed" : "$failures checks failed"}; "
      "file text in ${out.path}",
    );
    await tester.pumpWidget(const SizedBox());
    services.dispose();
    expect(failures, 0);
  });
}
