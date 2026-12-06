import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/mobile/mobile_back_scope.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/shell/shell_controller.dart";
import "package:toxen/toxen/interaction_mode.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ShellController shell;
  late MobileUiController ui;
  var exits = 0;
  final handlesBack = <bool>[];

  setUp(() {
    exits = 0;
    handlesBack.clear();
    shell = ShellController();
    ui = MobileUiController(shell);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == "SystemNavigator.pop") exits++;
          if (call.method == "SystemNavigator.setFrameworkHandlesBack") {
            handlesBack.add(call.arguments as bool);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    ui.dispose();
    shell.dispose();
  });

  Future<void> pumpScope(WidgetTester tester) async {
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        home: MobileBackScope(
          ui: ui,
          shell: shell,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump();
  }

  testWidgets("back closes the hero player, then leaves the app", (
    tester,
  ) async {
    await pumpScope(tester);
    ui.openHero();
    await tester.pump();

    await back(tester);
    expect(ui.isHeroOpen, isFalse);
    expect(exits, 0);

    await back(tester);
    expect(exits, 1);
  });

  testWidgets("back closes the sheet, then the panel, then leaves the app", (
    tester,
  ) async {
    await pumpScope(tester);
    ui.selectSection("songPanel");
    ui.openSheet();
    await tester.pump();

    await back(tester);
    expect(ui.isSheetOpen, isFalse);
    expect(shell.isPanelOpen, isTrue);
    expect(exits, 0);

    await back(tester);
    expect(shell.isPanelOpen, isFalse);
    expect(exits, 0);

    await back(tester);
    expect(exits, 1);
  });

  testWidgets("back from the hero player returns to the open library", (
    tester,
  ) async {
    await pumpScope(tester);
    ui.selectSection("songPanel");
    ui.openHero();
    await tester.pump();
    expect(shell.isPanelOpen, isTrue, reason: "the hero opens over the panel");

    await back(tester);
    expect(ui.isHeroOpen, isFalse);
    expect(shell.isPanelOpen, isTrue);
    expect(shell.section, "songPanel");

    await back(tester);
    expect(shell.isPanelOpen, isFalse);
    expect(exits, 0);
  });

  testWidgets("the hero player closes before anything under it", (
    tester,
  ) async {
    await pumpScope(tester);
    ui.openSheet();
    ui.openHero();
    expect(ui.isSheetOpen, isFalse, reason: "the hero player closes the sheet");
    shell.openPanel();
    ui.openSheet();
    await tester.pump();
    expect(ui.isHeroOpen, isTrue);

    await back(tester);
    expect(ui.isHeroOpen, isFalse);
    expect(ui.isSheetOpen, isTrue);
    expect(shell.isPanelOpen, isTrue);

    await back(tester);
    expect(ui.isSheetOpen, isFalse);
    expect(shell.isPanelOpen, isTrue);

    await back(tester);
    expect(shell.isPanelOpen, isFalse);
    expect(exits, 0);
  });

  // With `enableOnBackInvokedCallback` Android only sends back to Flutter
  // while the framework says it handles it; otherwise the system plays the
  // predictive back-to-home animation itself
  testWidgets("tells the system when back stays in the app", (tester) async {
    await pumpScope(tester);
    // The app only reports to the engine once it runs
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(handlesBack.lastOrNull ?? false, isFalse);

    ui.openHero();
    await tester.pump();
    expect(handlesBack.last, isTrue);

    await back(tester);
    expect(ui.isHeroOpen, isFalse);
    expect(handlesBack.last, isFalse);
    expect(exits, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets("the storyboard editor handles back on its own", (tester) async {
    var editorBacks = 0;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        home: MobileBackScope(
          ui: ui,
          shell: shell,
          // Stands in for the editor's own scope
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) => editorBacks++,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    shell.openPanel();
    shell.setMode(InteractionMode.storyboardEditor);
    await tester.pump();

    await back(tester);
    expect(editorBacks, 1);
    expect(shell.isPanelOpen, isTrue, reason: "the hidden panel stays");
    expect(exits, 0);

    // Back in the player, the panel closes first again
    shell.setMode(InteractionMode.player);
    shell.openPanel();
    await tester.pump();
    await back(tester);
    expect(shell.isPanelOpen, isFalse);
  });

  testWidgets("selecting the open section closes the panel", (tester) async {
    await pumpScope(tester);
    ui.selectSection("playlist");
    expect(shell.isPanelOpen, isTrue);
    expect(shell.section, "playlist");

    ui.selectSection("playlist");
    expect(shell.isPanelOpen, isFalse);
  });
}
