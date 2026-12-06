import "dart:typed_data";

import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel.dart";
import "package:toxen/components/sidepanel/sidepanel_content.dart";
import "package:toxen/components/sidepanel/sidepanel_strip.dart";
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

// A 1x1 PNG
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// A desktop without a window whose folders are in memory: the picture
/// folder holds the sidepanel background.
class _TestPlatform implements ToxenPlatform {
  final _appData = MemoryFolderAccess();
  final pictures = MemoryFolderAccess();
  final opened = <String>[];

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
  FolderAccess openFolder(String path, {bool readOnly = false}) {
    opened.add(path);
    return pictures;
  }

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
  late _TestPlatform platform;
  late ToxenServices services;

  setUpAll(loadRoboto);

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
    platform = _TestPlatform();
    await platform.pictures.writeBytes("panel.png", _png);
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

  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ToxenRoot(services: services, layout: ShellLayout.desktop),
    );
    services.shell.openSection("settings");
    // The first frame starts the slide, the second ends it
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Finder panelImages() => find.descendant(
    of: find.byType(Sidepanel),
    matching: find.byWidgetPredicate(
      (widget) => widget is Image && widget.image is MemoryImage,
    ),
  );

  testWidgets("the sidepanel background setting draws under the panel", (
    tester,
  ) async {
    Settings.set(SettingKeys.sidepanelBackground, "/pictures/panel.png");
    await pumpShell(tester);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(platform.opened, contains("/pictures"));
    expect(panelImages(), findsOneWidget);
  });

  testWidgets("without the setting or a theme image there is none", (
    tester,
  ) async {
    await pumpShell(tester);
    expect(panelImages(), findsNothing);
  });

  testWidgets("a file that isn't there draws nothing", (tester) async {
    Settings.set(SettingKeys.sidepanelBackground, "/pictures/missing.png");
    await pumpShell(tester);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(panelImages(), findsNothing);
  });

  testWidgets("closing and reopening the panel keeps the section's state", (
    tester,
  ) async {
    await pumpShell(tester);
    final before = tester.state(
      find.byType(SidepanelContent, skipOffstage: false),
    );
    services.shell.closePanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Still there and still drawn while the panel slides away
    expect(
      tester.state(find.byType(SidepanelContent, skipOffstage: false)),
      same(before),
    );
    final opacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(
            of: find.byType(SidepanelContent, skipOffstage: false),
            matching: find.byType(AnimatedOpacity, skipOffstage: false),
          )
          .first,
    );
    expect(opacity.opacity, 0);
    final fading = tester.renderObject<RenderAnimatedOpacity>(
      find
          .ancestor(
            of: find.byType(SidepanelContent, skipOffstage: false),
            matching: find.byType(AnimatedOpacity, skipOffstage: false),
          )
          .first,
    );
    expect(fading.opacity.value, greaterThan(0));
    expect(
      find.byType(SidepanelContent),
      findsOneWidget,
      reason: "the content is offstage while the panel still slides",
    );
    await tester.pump(const Duration(seconds: 1));
    services.shell.openPanel();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.state(find.byType(SidepanelContent, skipOffstage: false)),
      same(before),
    );
  });

  testWidgets("a strip item's hover glow fades out instead of lingering", (
    tester,
  ) async {
    await pumpShell(tester);
    // The open strip labels its items
    final item = find.ancestor(
      of: find.descendant(
        of: find.byType(SidepanelStrip),
        matching: find.text("About"),
      ),
      matching: find.byType(AnimatedContainer),
    );
    expect(item, findsOneWidget);
    // The strongest shadow the item paints now, as an alpha from 0 to 1
    double glow() {
      var alpha = 0.0;
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(of: item, matching: find.byType(DecoratedBox)),
      )) {
        final decoration = box.decoration;
        if (decoration is! BoxDecoration) continue;
        for (final shadow in decoration.boxShadow ?? const <BoxShadow>[]) {
          if (shadow.color.a > alpha) alpha = shadow.color.a;
        }
      }
      return alpha;
    }

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(item));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final hovered = glow();
    expect(hovered, greaterThan(0));

    await mouse.moveTo(const Offset(640, 700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // Halfway through the 300 ms fade the glow is mostly gone, as a CSS
    // shadow transition to none fades its colour
    expect(glow(), lessThan(hovered / 2));
    await tester.pump(const Duration(seconds: 1));
    expect(glow(), 0);
    // Hover highlights show in the desktop (traditional) highlight mode
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
