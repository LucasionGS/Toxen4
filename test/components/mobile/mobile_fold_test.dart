import "dart:ui" show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/mobile/fold_posture.dart";
import "package:toxen/components/mobile/mobile_form_factor.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/mobile/now_playing_controls.dart";
import "package:toxen/components/mobile/now_playing_cover.dart";
import "package:toxen/components/mobile/now_playing_pane.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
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

DisplayFeature _fold(
  Rect bounds, {
  DisplayFeatureType type = DisplayFeatureType.fold,
  DisplayFeatureState state = DisplayFeatureState.postureHalfOpened,
}) => DisplayFeature(bounds: bounds, type: type, state: state);

void main() {
  const screen = Size(940, 710);
  const horizontal = Rect.fromLTRB(0, 355, 940, 355);
  const vertical = Rect.fromLTRB(470, 0, 470, 710);

  group("FoldPosture", () {
    test("no features is a flat screen", () {
      final posture = FoldPosture.fromFeatures(const [], screen);
      expect(posture.horizontal, isNull);
      expect(posture.vertical, isNull);
      expect(posture.isTabletop, isFalse);
      expect(posture.isBook, isFalse);
    });

    test("a half-opened fold separates, by its direction", () {
      final tabletop = FoldPosture.fromFeatures([_fold(horizontal)], screen);
      expect(tabletop.horizontal, horizontal);
      expect(tabletop.isTabletop, isTrue);
      expect(tabletop.vertical, isNull);

      final book = FoldPosture.fromFeatures([_fold(vertical)], screen);
      expect(book.vertical, vertical);
      expect(book.isBook, isTrue);
      expect(book.horizontal, isNull);
    });

    test("a flat fold is just screen", () {
      final posture = FoldPosture.fromFeatures([
        _fold(vertical, state: DisplayFeatureState.postureFlat),
        _fold(horizontal, state: DisplayFeatureState.unknown),
      ], screen);
      expect(posture.isBook, isFalse);
      expect(posture.isTabletop, isFalse);
    });

    test("a hinge separates in every posture", () {
      for (final state in DisplayFeatureState.values) {
        final posture = FoldPosture.fromFeatures([
          _fold(
            const Rect.fromLTRB(460, 0, 480, 710),
            type: DisplayFeatureType.hinge,
            state: state,
          ),
        ], screen);
        expect(posture.isBook, isTrue, reason: "$state");
      }
    });

    test("cutouts and features that don't cross the screen are ignored", () {
      final posture = FoldPosture.fromFeatures([
        _fold(
          const Rect.fromLTRB(400, 0, 540, 30),
          type: DisplayFeatureType.cutout,
          state: DisplayFeatureState.unknown,
        ),
        // A short hinge doesn't cut the screen in two
        _fold(
          const Rect.fromLTRB(470, 0, 470, 200),
          type: DisplayFeatureType.hinge,
        ),
        // A fold at the very edge leaves one side nothing
        _fold(const Rect.fromLTRB(10, 0, 10, 710)),
      ], screen);
      expect(posture.isBook, isFalse);
      expect(posture.isTabletop, isFalse);
    });
  });

  group("MobileFormFactor with a fold", () {
    test("no fold changes nothing", () {
      expect(
        MobileFormFactor.fromSize(const Size(800, 1000)),
        MobileFormFactor.rail,
      );
      expect(
        MobileFormFactor.fromSize(const Size(412, 915)),
        MobileFormFactor.phone,
      );
    });

    test("a book fold gives a narrower tablet two panes", () {
      final book = FoldPosture.fromFeatures([
        _fold(const Rect.fromLTRB(400, 0, 400, 1000)),
      ], const Size(800, 1000));
      expect(
        MobileFormFactor.fromSize(const Size(800, 1000), fold: book),
        MobileFormFactor.twoPane,
      );
    });

    test("a phone-sized screen or a tabletop fold keep their layout", () {
      final book = FoldPosture.fromFeatures([
        _fold(const Rect.fromLTRB(206, 0, 206, 915)),
      ], const Size(412, 915));
      expect(
        MobileFormFactor.fromSize(const Size(412, 915), fold: book),
        MobileFormFactor.phone,
      );
      final tabletop = FoldPosture.fromFeatures([
        _fold(const Rect.fromLTRB(0, 500, 800, 500)),
      ], const Size(800, 1000));
      expect(
        MobileFormFactor.fromSize(const Size(800, 1000), fold: tabletop),
        MobileFormFactor.rail,
      );
    });
  });

  group("the mobile shell on a foldable", () {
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
      List<DisplayFeature> features = const [],
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.displayFeatures = features;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ToxenRoot(services: services, layout: ShellLayout.mobile),
      );
      await tester.pump(const Duration(seconds: 1));
      // The fold is localized after the first frame
      await tester.pump();
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    testWidgets("tabletop: the cover above the fold, the controls below", (
      tester,
    ) async {
      await pumpShell(tester, screen, features: [_fold(horizontal)]);
      await settle(tester);
      final cover = tester.getRect(find.byType(NowPlayingCover));
      final controls = tester.getRect(find.byType(NowPlayingTransport));
      expect(cover.bottom, lessThanOrEqualTo(horizontal.top));
      expect(controls.top, greaterThanOrEqualTo(horizontal.bottom));
      expect(controls.bottom, lessThanOrEqualTo(screen.height));
      expect(tester.takeException(), isNull);
    });

    testWidgets("tabletop: nothing sits on a hinge with a thickness", (
      tester,
    ) async {
      const hinge = Rect.fromLTRB(0, 340, 940, 380);
      await pumpShell(
        tester,
        screen,
        features: [
          _fold(
            hinge,
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureFlat,
          ),
        ],
      );
      await settle(tester);
      expect(
        tester.getRect(find.byType(NowPlayingCover)).bottom,
        lessThanOrEqualTo(hinge.top),
      );
      expect(
        tester.getRect(find.byType(NowPlayingTransport)).top,
        greaterThanOrEqualTo(hinge.bottom),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets("tabletop: the modal Now playing splits too", (tester) async {
      // A phone-sized screen: the modal player, with a fold across it
      const size = Size(412, 915);
      const fold = Rect.fromLTRB(0, 457, 412, 457);
      await pumpShell(tester, size, features: [_fold(fold)]);
      MobileUiController.of(services.shell).openHero();
      await settle(tester);
      expect(
        tester.getRect(find.byType(NowPlayingCover)).bottom,
        lessThanOrEqualTo(fold.top),
      );
      expect(
        tester.getRect(find.byType(NowPlayingTransport)).top,
        greaterThanOrEqualTo(fold.bottom),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      "book: the section ends at the fold, Now playing starts after",
      (tester) async {
        await pumpShell(tester, screen, features: [_fold(vertical)]);
        // Nothing open: Now playing stays right of the fold
        var pane = tester.getRect(find.byType(NowPlayingPane));
        expect(pane.left, greaterThanOrEqualTo(vertical.right));
        expect(pane.right, screen.width);

        services.shell.openSection("songPanel");
        await settle(tester);
        final section = tester.getRect(find.byType(SidepanelContent));
        pane = tester.getRect(find.byType(NowPlayingPane));
        expect(section.right, lessThanOrEqualTo(vertical.left));
        expect(section.right, closeTo(vertical.left, 1));
        expect(pane.left, greaterThanOrEqualTo(vertical.right));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets("no display features leaves the layouts as they were", (
      tester,
    ) async {
      await pumpShell(tester, screen);
      services.shell.openSection("songPanel");
      await settle(tester);
      final section = tester.getRect(find.byType(SidepanelContent));
      final pane = tester.getRect(find.byType(NowPlayingPane));
      expect(section.width, inInclusiveRange(360, 480));
      expect(pane.left, section.right);
      // Cover over the controls, as in portrait
      final cover = tester.getRect(find.byType(NowPlayingCover));
      final controls = tester.getRect(find.byType(NowPlayingTransport));
      expect(cover.bottom, lessThanOrEqualTo(controls.top));
      expect(tester.takeException(), isNull);
    });
  });
}
