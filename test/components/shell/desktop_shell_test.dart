import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/app_bar/app_bar_button.dart";
import "package:toxen/components/music_controls/music_controls.dart";
import "package:toxen/components/music_controls/progress_bar.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/components/sidepanel/sidepanel_painters.dart";
import "package:toxen/components/sidepanel/sidepanel_strip.dart";
import "package:toxen/theme/kit/toxen_press_focus.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_metrics.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/platform/window_controller.dart";
import "package:toxen/toxen/settings.dart";

import "../../fakes/fake_audio_engine.dart";
import "../../theme/kit_harness.dart";

/// A desktop without a window whose folders are in memory.
class _TestPlatform implements ToxenPlatform {
  final _appData = MemoryFolderAccess();

  @override
  bool get isDesktop => true;

  @override
  bool get isMobile => false;

  @override
  bool get isWeb => false;

  @override
  final WindowController window = NoWindowController();

  @override
  FolderAccess get appData => _appData;

  @override
  FolderAccess openFolder(String path, {bool readOnly = false}) => _appData;

  @override
  bool get canPickFolders => true;

  @override
  bool get canOpenFileManager => false;

  @override
  bool get canPickFolderFiles => false;

  @override
  String? get defaultLibraryFolder => null;

  @override
  String? get nativeLibraryUnavailableReason => null;

  @override
  Stream<List<PickedFile>> get fileDrops => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ToxenServices services;

  setUpAll(loadRoboto);

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
    final platform = _TestPlatform();
    services = ToxenServices.create(
      platform: platform,
      player: MusicPlayerController(
        engine: FakeAudioEngine(),
        mediaTools: const NoMediaTools(),
      ),
      importer: Toxen3Importer(platform),
    );
    services.shell.isIdleDetectionEnabled = false;
  });

  tearDown(Notify.dismissAll);

  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ToxenRoot(services: services, layout: ShellLayout.desktop),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openPanel(WidgetTester tester) async {
    services.shell.openSection("settings");
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Rect controls(WidgetTester tester) =>
      tester.getRect(find.byType(MusicControls));

  group("the music controls", () {
    testWidgets("sit centred while the panel is closed", (tester) async {
      await pumpShell(tester);
      final rect = controls(tester);
      expect(rect.center.dx, closeTo(640, 0.5));
      expect(rect.width, closeTo(1280 * 0.95 - 128, 0.5));
    });

    testWidgets("move beside a panel open on the left", (tester) async {
      await pumpShell(tester);
      await openPanel(tester);
      const panel = 640.0; // Half the body by default
      final rect = controls(tester);
      expect(rect.left, greaterThan(panel));
      expect(rect.right, lessThanOrEqualTo(1280));
      expect(rect.center.dx, closeTo(panel + (1280 - panel) / 2, 0.5));

      // The Progress Bar visualizer style follows the bar
      final bar = services.background.progressBarRect.value!;
      expect(bar.left, greaterThan(rect.left));
      expect(bar.right, lessThan(rect.right));
      expect(
        tester.getRect(find.byType(ProgressBar)).intersect(bar),
        bar,
        reason: "the reported rectangle is the bar's",
      );

      // Clicking them plays instead of closing the panel
      await tester.tap(find.bySemanticsLabel("Play"));
      await tester.pump();
      expect(services.shell.isPanelOpen, isTrue);

      // They follow the panel back
      services.shell.closePanel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final sliding = controls(tester);
      expect(sliding.center.dx, lessThan(rect.center.dx));
      expect(sliding.center.dx, greaterThan(640));
      await tester.pump(const Duration(seconds: 1));
      expect(controls(tester).center.dx, closeTo(640, 0.5));
    });

    testWidgets("move beside a panel open on the right", (tester) async {
      Settings.set(SettingKeys.panelDirection, "right");
      await pumpShell(tester);
      await openPanel(tester);
      const panel = 640.0; // Half the body by default
      final rect = controls(tester);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThan(1280 - panel));
    });

    testWidgets("fade out when the panel leaves them no room", (tester) async {
      Settings.set(SettingKeys.panelWidth, 1100.0);
      await pumpShell(tester);
      await openPanel(tester);
      final opacity = tester.widget<AnimatedOpacity>(
        find
            .ancestor(
              of: find.byType(MusicControls),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      );
      expect(opacity.opacity, 0);
      // Toasts don't keep clearing controls that aren't there
      await tester.pump();
      expect(Notify.bottomInset.value, 0);
    });

    testWidgets("move aside at once for a vertical panel", (tester) async {
      Settings.set(SettingKeys.panelVerticalTransition, true);
      await pumpShell(tester);
      services.shell.openSection("settings");
      await tester.pump();
      // Early in the rise the panel already has its full width, so the
      // controls head beside it, not to where a sideways slide would be
      while (services.shell.panelOpenFraction.value == 0) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(services.shell.panelOpenFraction.value, lessThan(0.5));
      final target = tester.widget<AnimatedPositioned>(
        find.ancestor(
          of: find.byType(MusicControls),
          matching: find.byType(AnimatedPositioned),
        ),
      );
      const panel = 640.0;
      expect(target.left, greaterThan(panel));
      await tester.pump(const Duration(seconds: 1));
      expect(controls(tester).left, greaterThan(panel));
    });

    testWidgets("show on/off toggles with a dot and a tooltip", (tester) async {
      await pumpShell(tester);
      final colors = tester.element(find.byType(MusicControls)).toxenColors;
      Finder dots() => find.descendant(
        of: find.byType(MusicControls),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle &&
              (widget.decoration! as BoxDecoration).color == colors.accentColor,
        ),
      );
      expect(dots(), findsNothing);
      expect(find.byTooltip("Shuffle (off)"), findsOneWidget);
      // What the player's setter stores, without its delayed save
      Settings.set(SettingKeys.shuffle, true);
      await tester.pump();
      expect(dots(), findsOneWidget);
      expect(find.byTooltip("Shuffle (on)"), findsOneWidget);
    });

    testWidgets("sit on a glass pill, flat in low performance mode", (
      tester,
    ) async {
      await pumpShell(tester);
      BackdropFilter pill() => tester.widget<BackdropFilter>(
        find.descendant(
          of: find.byType(MusicControls),
          matching: find.byType(BackdropFilter),
        ),
      );
      expect(pill().enabled, isTrue);
      Settings.set(SettingKeys.lowPerformanceMode, true);
      await tester.pump();
      expect(pill().enabled, isFalse);
    });
  });

  group("toasts", () {
    testWidgets("clear the controls", (tester) async {
      await pumpShell(tester);
      Notify.log("Library reloaded.", expiresIn: null);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final toast = tester.getRect(
        find
            .ancestor(
              of: find.text("Library reloaded."),
              matching: find.byType(DecoratedBox),
            )
            .last,
      );
      expect(toast.bottom, lessThanOrEqualTo(controls(tester).top));
    });

    testWidgets("a toast with an action lays out its button", (tester) async {
      await pumpShell(tester);
      var undone = false;
      Notify.notify(
        message: "Removed from the queue.",
        expiresIn: null,
        actions: [ToastAction(label: "Undo", onPressed: () => undone = true)],
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.text("Undo")).width, greaterThan(10));
      await tester.tap(find.text("Undo"));
      expect(undone, isTrue);
    });

    testWidgets("info takes the info colour", (tester) async {
      await pumpShell(tester);
      Notify.log("Library reloaded.", expiresIn: null);
      await tester.pump();
      final colors = tester.element(find.byType(MusicControls)).toxenColors;
      final bars = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color == colors.infoColor,
      );
      expect(bars, findsOneWidget);
    });
  });

  group("the sidepanel", () {
    testWidgets("hover lifts the shadow without rebuilding the section", (
      tester,
    ) async {
      await pumpShell(tester);
      await openPanel(tester);
      final before = tester.widget(find.byType(SidepanelContent));
      PanelShadowPainter shadow() =>
          tester
                  .widget<CustomPaint>(
                    find
                        .ancestor(
                          of: find.byType(SidepanelStrip),
                          matching: find.byWidgetPredicate(
                            (widget) =>
                                widget is CustomPaint &&
                                widget.painter is PanelShadowPainter,
                          ),
                        )
                        .first,
                  )
                  .painter!
              as PanelShadowPainter;
      expect(shadow().shadows, ToxenMetrics.shadowSidepanel);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(300, 300));
      await tester.pump();
      expect(shadow().shadows, ToxenMetrics.shadowSidepanelHover);
      expect(
        tester.widget(find.byType(SidepanelContent)),
        same(before),
        reason: "the section isn't rebuilt",
      );
      await mouse.moveTo(const Offset(1200, 300));
      await tester.pump();
      expect(shadow().shadows, ToxenMetrics.shadowSidepanel);
      expect(tester.widget(find.byType(SidepanelContent)), same(before));
    });

    testWidgets("drops its blur in low performance mode", (tester) async {
      await pumpShell(tester);
      await openPanel(tester);
      BackdropFilter blur() => tester.widget<BackdropFilter>(
        find
            .descendant(
              of: find.byType(Sidepanel),
              matching: find.byType(BackdropFilter),
            )
            .first,
      );
      expect(blur().enabled, isTrue);
      Settings.set(SettingKeys.lowPerformanceMode, true);
      await tester.pump();
      expect(blur().enabled, isFalse);
    });
  });

  testWidgets("Tab shows the focus ring on app bar buttons and strip items", (
    tester,
  ) async {
    Settings.set(SettingKeys.exposePanelIcons, true);
    await pumpShell(tester);
    bool isRingShown(Type owner) => tester
        .widgetList<ToxenFocusRing>(
          find.descendant(
            of: find.byType(owner),
            matching: find.byType(ToxenFocusRing),
          ),
        )
        .any((ring) => ring.focused);
    var appBarRing = false;
    var stripRing = false;
    for (var i = 0; i < 40 && !(appBarRing && stripRing); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      appBarRing |= isRingShown(AppBarButton);
      stripRing |= isRingShown(SidepanelStrip);
    }
    expect(appBarRing, isTrue);
    expect(stripRing, isTrue);
  });
}
