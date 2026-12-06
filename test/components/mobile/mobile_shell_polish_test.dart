import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/background/background_stack.dart";
import "package:toxen/components/mobile/mobile_nav_bar.dart";
import "package:toxen/components/mobile/mobile_surfaces.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/mobile/now_playing_mode.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/theme/toxen_metrics.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/settings.dart";

import "../../theme/kit_harness.dart";
import "mobile_player_harness.dart";

/// [PhonePlatform] with what the whole shell reads on top.
class _ShellPlatform extends PhonePlatform {
  @override
  bool get canPickFolders => true;

  @override
  bool get canPickFolderFiles => false;

  @override
  String? get defaultLibraryFolder => null;

  @override
  String? get nativeLibraryUnavailableReason => null;

  @override
  Stream<List<PickedFile>> get fileDrops => const Stream.empty();
}

void main() {
  late ToxenServices services;

  setUpAll(loadRoboto);

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
    final platform = _ShellPlatform();
    services = ToxenServices.create(
      platform: platform,
      player: SpyPlayer(playing: testSong("now", title: "Playing now")),
      importer: Toxen3Importer(platform),
    );
    services.shell.isIdleDetectionEnabled = false;
  });

  Future<void> pumpShell(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ToxenRoot(services: services, layout: ShellLayout.mobile),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  bool isBackgroundTicking(WidgetTester tester) =>
      TickerMode.valuesOf(tester.element(find.byType(BackgroundStack))).enabled;

  testWidgets("the visualizer mode's background reaches the screen bottom", (
    tester,
  ) async {
    NowPlayingMode.visualizer.save();
    await pumpShell(tester);
    final closed = tester.getRect(find.byType(BackgroundStack));
    expect(closed.bottom, 915 - ToxenMetrics.mobileTabBarHeight);

    MobileUiController.of(services.shell).openHero();
    await settle(tester);
    final open = tester.getRect(find.byType(BackgroundStack));
    expect(open.bottom, 915, reason: "no black band where the tab bar was");
    // The subtitles keep their place above the bottom
    final stack = tester.widget<BackgroundStack>(find.byType(BackgroundStack));
    expect(
      stack.bottomInset,
      ToxenMetrics.mobileMiniPlayerHeight + ToxenMetrics.mobileTabBarHeight,
    );

    MobileUiController.of(services.shell).closeHero();
    await settle(tester);
    expect(tester.getRect(find.byType(BackgroundStack)), closed);
  });

  testWidgets("the background pauses under the cover mode and resumes", (
    tester,
  ) async {
    await pumpShell(tester);
    expect(isBackgroundTicking(tester), isTrue);

    final ui = MobileUiController.of(services.shell)..openHero();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      isBackgroundTicking(tester),
      isTrue,
      reason: "still in view while the hero slides up",
    );
    await settle(tester);
    expect(isBackgroundTicking(tester), isFalse);

    ui.closeHero();
    await tester.pump();
    expect(isBackgroundTicking(tester), isTrue, reason: "at once");
    await settle(tester);
    expect(isBackgroundTicking(tester), isTrue);
  });

  testWidgets("the visualizer mode keeps the background running", (
    tester,
  ) async {
    NowPlayingMode.visualizer.save();
    await pumpShell(tester);
    MobileUiController.of(services.shell).openHero();
    await settle(tester);
    expect(isBackgroundTicking(tester), isTrue);
  });

  testWidgets("an open section pauses the background under it", (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text("Music"));
    await settle(tester);
    expect(isBackgroundTicking(tester), isFalse);
    await tester.tap(find.text("Music"));
    await tester.pump();
    expect(isBackgroundTicking(tester), isTrue);
  });

  testWidgets("switching sections fades one into the next", (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text("Music"));
    await settle(tester);
    await tester.tap(find.text("Playlist"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.byType(SidepanelContent),
      findsNWidgets(2),
      reason: "the old section fades out under the new one",
    );
    await settle(tester);
    expect(find.byType(SidepanelContent), findsOneWidget);
  });

  testWidgets("near-opaque bars draw no blur", (tester) async {
    await pumpShell(tester);
    final filters = tester.widgetList<BackdropFilter>(
      find.descendant(
        of: find.byType(MobileBlurBox),
        matching: find.byType(BackdropFilter),
      ),
    );
    expect(filters, isNotEmpty);
    expect(filters.every((filter) => !filter.enabled), isTrue);
  });

  testWidgets("a light fill keeps the blur, low performance mode drops it", (
    tester,
  ) async {
    const decoration = BoxDecoration(color: Color(0x80000000));
    Widget box() => const MobileBlurBox(
      decoration: decoration,
      child: SizedBox(width: 10, height: 10),
    );
    await tester.pumpWidget(testApp(services, box()));
    BackdropFilter filter() =>
        tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(filter().enabled, isTrue);
    expect(filter().filter, isA<ui.ImageFilter>());

    Settings.set(SettingKeys.lowPerformanceMode, true);
    await tester.pump();
    expect(filter().enabled, isFalse);
  });

  testWidgets("the tab bar fits large system text", (tester) async {
    // Without a song: the mini player's own text is its builder's to fit
    (services.player as SpyPlayer).playing = null;
    await pumpShell(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    final bar = tester.getRect(find.byType(MobileNavBar));
    expect(bar.height, ToxenMetrics.mobileTabBarHeight);
    for (final label in ["Music", "Playlist", "Effects", "More"]) {
      final text = tester.getRect(find.text(label));
      expect(text.top, greaterThanOrEqualTo(bar.top), reason: label);
      expect(text.bottom, lessThanOrEqualTo(bar.bottom), reason: label);
    }
  });

  testWidgets("a pressed tab dips", (tester) async {
    await pumpShell(tester);
    final tab = find.ancestor(
      of: find.text("Music"),
      matching: find.byType(MobileNavTab),
    );
    final scale = find.descendant(
      of: tab,
      matching: find.byType(AnimatedScale),
    );
    final gesture = await tester.startGesture(tester.getCenter(tab));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<AnimatedScale>(scale).scale, lessThan(1));
    await gesture.up();
    await settle(tester);
    expect(tester.widget<AnimatedScale>(scale).scale, 1);
  });
}
