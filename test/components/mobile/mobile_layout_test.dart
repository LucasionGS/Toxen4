import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/app_bar/toxen_app_bar.dart";
import "package:toxen/components/mobile/hero_player.dart";
import "package:toxen/components/mobile/mini_player.dart";
import "package:toxen/components/mobile/mobile_form_factor.dart";
import "package:toxen/components/mobile/mobile_nav_bar.dart";
import "package:toxen/components/mobile/mobile_nav_rail.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/mobile/now_playing_controls.dart";
import "package:toxen/components/mobile/now_playing_cover.dart";
import "package:toxen/components/mobile/now_playing_mode.dart";
import "package:toxen/components/mobile/now_playing_pane.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/components/sidepanel/sidepanel_image.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/interaction_mode.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/settings.dart";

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
  group("MobileFormFactor", () {
    test("upright phones keep the tab bar", () {
      expect(
        MobileFormFactor.fromSize(const Size(412, 915)),
        MobileFormFactor.phone,
      );
      expect(
        MobileFormFactor.fromSize(const Size(360, 640)),
        MobileFormFactor.phone,
      );
    });

    test("a phone on its side gets the rail", () {
      expect(
        MobileFormFactor.fromSize(const Size(915, 412)),
        MobileFormFactor.rail,
      );
      expect(MobileFormFactor.rail.hasRail, isTrue);
      expect(MobileFormFactor.phone.hasRail, isFalse);
    });

    test("tablets get the rail, and two panes once wide enough", () {
      // An upright tablet is under the two-pane width
      expect(
        MobileFormFactor.fromSize(const Size(800, 1280)),
        MobileFormFactor.rail,
      );
      expect(
        MobileFormFactor.fromSize(const Size(1280, 800)),
        MobileFormFactor.twoPane,
      );
      expect(
        MobileFormFactor.fromSize(const Size(1024, 1366)),
        MobileFormFactor.twoPane,
      );
    });
  });

  group("the mobile shell", () {
    late SpyPlayer player;
    late ToxenServices services;

    setUp(() async {
      await Settings.load(MemoryFolderAccess());
      player = SpyPlayer(playing: testSong("now", title: "Playing now"));
      final platform = _ShellPlatform();
      services = ToxenServices.create(
        platform: platform,
        player: player,
        importer: Toxen3Importer(platform),
      );
      services.shell.isIdleDetectionEnabled = false;
    });

    Future<void> pumpShell(
      WidgetTester tester,
      Size size, {
      FakeViewPadding padding = FakeViewPadding.zero,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = padding;
      tester.view.viewPadding = padding;
      addTearDown(tester.view.reset);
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

    testWidgets("an upright phone keeps the bottom bar and no rail", (
      tester,
    ) async {
      await pumpShell(tester, const Size(412, 915));
      expect(find.byType(MobileNavBar), findsOneWidget);
      expect(find.byType(MobileNavRail), findsNothing);
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.byType(NowPlayingPane), findsNothing);
    });

    testWidgets("a phone on its side moves the tabs into a rail", (
      tester,
    ) async {
      await pumpShell(tester, const Size(915, 412));
      expect(find.byType(MobileNavBar), findsNothing);
      expect(find.byType(MobileNavRail), findsOneWidget);
      final rail = tester.getRect(find.byType(MobileNavRail));
      final mini = tester.getRect(find.byType(MiniPlayer));
      expect(rail.left, 0);
      expect(mini.left, rail.right, reason: "the mini player starts at it");
      expect(mini.bottom, 412);

      // A tab of the rail opens its section beside it
      await tester.tap(find.text("Music"));
      await settle(tester);
      expect(services.shell.isPanelOpen, isTrue);
      final panel = tester.getRect(find.byType(SidepanelContent));
      expect(panel.left, rail.right);
      expect(panel.bottom, lessThanOrEqualTo(mini.top));

      // Every tab, short label or long, fills the rail's width
      for (final label in ["Music", "Playlist", "More"]) {
        final tab = find.ancestor(
          of: find.text(label),
          matching: find.byType(MobileNavTab),
        );
        expect(tester.getSize(tab).width, MobileNavRail.width, reason: label);
      }
    });

    testWidgets("Now playing on its side puts the cover left of the controls", (
      tester,
    ) async {
      await pumpShell(tester, const Size(915, 412));
      MobileUiController.of(services.shell).openHero();
      await settle(tester);
      final cover = tester.getRect(find.byType(NowPlayingCover));
      final controls = tester.getRect(find.byType(NowPlayingTransport));
      expect(cover.right, lessThan(controls.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      "a large screen docks the visualizer's controls at the bottom",
      (tester) async {
        NowPlayingMode.visualizer.save();
        addTearDown(NowPlayingMode.cover.save);
        // An unfolded phone: two panes, Now playing alone
        await pumpShell(tester, const Size(940, 710));
        final pane = tester.getRect(find.byType(NowPlayingPane));
        final controls = tester.getRect(find.byType(NowPlayingTransport));
        expect(controls.width, greaterThan(pane.width * 0.8), reason: "docked");
        expect(controls.top, greaterThan(pane.center.dy));
        expect(controls.center.dx, closeTo(pane.center.dx, 24));
        expect(tester.takeException(), isNull);

        // A phone on its side keeps the column beside the visualizer
        await pumpShell(tester, const Size(915, 412));
        MobileUiController.of(services.shell).openHero();
        await settle(tester);
        final column = tester.getRect(find.byType(NowPlayingTransport));
        expect(column.width, lessThan(915 * 0.6));
      },
    );

    testWidgets(
      "a wide tablet shows the section and Now playing side by side",
      (tester) async {
        await pumpShell(tester, const Size(1280, 800));
        expect(find.byType(MobileNavRail), findsOneWidget);
        expect(find.byType(MobileNavBar), findsNothing);
        expect(find.byType(MiniPlayer), findsNothing);
        expect(find.byType(HeroPlayer), findsNothing);
        // Nothing open: Now playing takes everything right of the rail
        final rail = tester.getRect(find.byType(MobileNavRail));
        var pane = tester.getRect(find.byType(NowPlayingPane));
        expect(pane.left, rail.right);
        expect(pane.right, 1280);

        services.shell.openSection("songPanel");
        await settle(tester);
        final section = tester.getRect(find.byType(SidepanelContent));
        pane = tester.getRect(find.byType(NowPlayingPane));
        expect(section.left, rail.right);
        expect(section.width, inInclusiveRange(360, 480));
        expect(pane.left, section.right);
        expect(pane.right, 1280);
        expect(find.byType(NowPlayingTransport), findsOneWidget);
      },
    );

    testWidgets("an open section shows the sidepanel image behind it", (
      tester,
    ) async {
      await pumpShell(tester, const Size(390, 844));
      services.shell.openSection("settings");
      await settle(tester);
      final section = find.byType(SidepanelContent);
      expect(section, findsOneWidget);
      // The image layer shares the overlay with the section, under it
      final image = find.byType(SidepanelImage);
      expect(image, findsOneWidget);
      expect(tester.getRect(image).contains(tester.getCenter(section)), isTrue);
    });

    testWidgets("the hero player can't stay open on two panes", (tester) async {
      await pumpShell(tester, const Size(1280, 800));
      final ui = MobileUiController.of(services.shell);
      ui.openHero();
      await settle(tester);
      expect(ui.isHeroOpen, isFalse);
    });

    testWidgets("the app draws behind the system bars and clears them", (
      tester,
    ) async {
      await pumpShell(
        tester,
        const Size(412, 915),
        padding: const FakeViewPadding(top: 24, bottom: 24),
      );
      final appBar = tester.getRect(find.byType(ToxenAppBar));
      expect(appBar.top, 24, reason: "under the status bar");
      final bar = tester.getRect(find.byType(MobileNavBar));
      expect(bar.bottom, 915, reason: "its colour runs behind the nav bar");
      final tab = tester.getRect(find.text("Music"));
      expect(tab.bottom, lessThan(915 - 24));

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(region.value.statusBarColor, const Color(0x00000000));
      expect(region.value.systemNavigationBarColor, const Color(0x00000000));
      expect(region.value.statusBarIconBrightness, Brightness.light);
      expect(region.value.systemNavigationBarIconBrightness, Brightness.light);
    });

    testWidgets("the storyboard editor gets the app bar's height", (
      tester,
    ) async {
      await pumpShell(
        tester,
        const Size(780, 400),
        padding: const FakeViewPadding(top: 24),
      );
      expect(find.byType(ToxenAppBar), findsOneWidget);
      services.shell.setMode(InteractionMode.storyboardEditor);
      await tester.pump();
      expect(find.byType(ToxenAppBar), findsNothing);
      // The editor starts under the status bar
      expect(tester.getRect(find.byType(StoryboardEditor)).top, 24);

      services.shell.setMode(InteractionMode.player);
      await tester.pump();
      expect(find.byType(ToxenAppBar), findsOneWidget);
    });

    testWidgets("the rail keeps clear of a cutout on its side", (tester) async {
      await pumpShell(
        tester,
        const Size(915, 412),
        padding: const FakeViewPadding(left: 32, top: 24, bottom: 16),
      );
      final tab = tester.getRect(find.text("Music"));
      expect(tab.left, greaterThan(32));
      final mini = tester.getRect(find.byType(MiniPlayer));
      expect(mini.bottom, 412);
      expect(
        tester.getRect(find.text("Playing now")).bottom,
        lessThan(412 - 16),
      );
    });
  });
}
