import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/effects_panel/mobile_effects_page.dart";
import "package:toxen/components/mobile/mobile_ui_controller.dart";
import "package:toxen/components/settings_panel/mobile_settings_page.dart";
import "package:toxen/components/settings_panel/mobile_settings_root.dart";
import "package:toxen/components/settings_panel/settings_tabs.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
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

import "../../fakes/fake_audio_engine.dart";

/// A phone: only what the shell and the sections read is real.
class _PhonePlatform implements ToxenPlatform {
  final _appData = MemoryFolderAccess();

  @override
  final DiscordPresence discordPresence = const NoDiscordPresence();

  @override
  final UpdatePlatform updates = const NoUpdatePlatform();

  @override
  bool get isDesktop => false;

  @override
  bool get isMobile => true;

  @override
  bool get isWeb => false;

  @override
  final WindowController window = NoWindowController();

  @override
  FolderAccess get appData => _appData;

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
  late MobileUiController ui;

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
    final platform = _PhonePlatform();
    services = ToxenServices.create(
      platform: platform,
      player: MusicPlayerController(
        engine: FakeAudioEngine(),
        mediaTools: const NoMediaTools(),
      ),
      importer: Toxen3Importer(platform),
    );
    services.shell.isIdleDetectionEnabled = false;
    ui = MobileUiController.of(services.shell);
  });

  Future<void> pumpPhone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ToxenRoot(services: services, layout: ShellLayout.mobile),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 1));

  group("settings", () {
    testWidgets("the root lists the categories and a tap opens its page", (
      tester,
    ) async {
      await pumpPhone(tester);
      services.shell.openSection("settings");
      await settle(tester);
      expect(find.byType(MobileSettingsRoot), findsOneWidget);
      expect(find.text("Sidepanel"), findsOneWidget);
      expect(find.text("Panel direction, icons and track list"), findsOne);

      await tester.tap(find.text("Sidepanel"));
      await settle(tester);
      expect(ui.settingsPage, "sidepanel");
      expect(find.byType(MobileSettingsRoot), findsNothing);
      expect(find.byType(MobileSettingsPage), findsOneWidget);
      expect(find.text("Drag To Scroll"), findsOneWidget);
    });

    testWidgets("the back arrow returns to the list", (tester) async {
      await pumpPhone(tester);
      ui.openSettingsPage("general");
      await settle(tester);
      expect(find.byType(MobileSettingsPage), findsOneWidget);

      await tester.tap(find.bySemanticsLabel("Back to settings"));
      await settle(tester);
      expect(ui.settingsPage, isNull);
      expect(find.byType(MobileSettingsRoot), findsOneWidget);
      expect(services.shell.isPanelOpen, isTrue);
    });

    testWidgets("Android back leaves the page, then the panel", (tester) async {
      await pumpPhone(tester);
      ui.openSettingsPage("controls");
      await settle(tester);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(ui.settingsPage, isNull);
      expect(services.shell.isPanelOpen, isTrue);
      expect(find.byType(MobileSettingsRoot), findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(services.shell.isPanelOpen, isFalse);
    });

    testWidgets("closing the panel resets Settings to the list", (
      tester,
    ) async {
      await pumpPhone(tester);
      ui.openSettingsPage("general");
      await settle(tester);
      services.shell.closePanel();
      await settle(tester);
      expect(ui.settingsPage, isNull);

      services.shell.openSection("settings");
      await settle(tester);
      expect(find.byType(MobileSettingsRoot), findsOneWidget);
    });

    testWidgets("a category page scrolls by touch under its title bar", (
      tester,
    ) async {
      await pumpPhone(tester);
      tester.view.physicalSize = const Size(412, 500);
      ui.openSettingsPage("sidepanel");
      await settle(tester);
      final scroll = find.descendant(
        of: find.byType(MobileSettingsPage),
        matching: find.byType(SingleChildScrollView),
      );
      final state = tester.state<ScrollableState>(
        find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
      );
      expect(state.position.maxScrollExtent, greaterThan(50));
      await tester.drag(scroll, const Offset(0, -200));
      await settle(tester);
      expect(state.position.pixels, greaterThan(50));
      // The title bar stays
      expect(find.bySemanticsLabel("Back to settings"), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets("every category page fits a 412 dp phone", (tester) async {
      await pumpPhone(tester);
      final tabs = [
        for (final tab in settingsTabs)
          if (tab.isAvailable(services.platform)) tab,
      ];
      for (final tab in tabs) {
        ui.openSettingsPage(tab.id);
        await settle(tester);
        expect(find.byType(MobileSettingsPage), findsOneWidget, reason: tab.id);
        expect(tester.takeException(), isNull, reason: tab.id);
        ui.closeSettingsPage();
        await settle(tester);
      }
    });
  });

  testWidgets("the More sheet sections lay out on a 412 dp phone", (
    tester,
  ) async {
    await pumpPhone(tester);
    for (final id in ["importSong", "stats", "changelogs", "subtitleEditor"]) {
      services.shell.openSection(id);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: id);
    }
  });

  group("effects", () {
    Future<void> openEffects(WidgetTester tester) async {
      await pumpPhone(tester);
      services.shell.openSection("effects");
      await settle(tester);
      expect(find.byType(MobileEffectsPage), findsOneWidget);
    }

    testWidgets("a slider writes the setting the desktop panel writes", (
      tester,
    ) async {
      Settings.set(SettingKeys.audioEffectsEnabled, true);
      await openEffects(tester);
      final slider = find.byType(Slider).first;
      expect(tester.getSize(slider).height, greaterThanOrEqualTo(48));

      await tester.drag(slider, const Offset(1000, 0));
      await settle(tester);
      expect(Settings.get(SettingKeys.audioReverbLevel), 100);
    });

    testWidgets("the switch and a group's Reset write their settings", (
      tester,
    ) async {
      await openEffects(tester);
      await tester.tap(find.text("Enable Audio Effects"));
      await settle(tester);
      expect(Settings.get(SettingKeys.audioEffectsEnabled), isTrue);

      Settings.set(SettingKeys.audioEchoLevel, 40.0);
      Settings.set(SettingKeys.crossfadeDuration, 8.0);
      await tester.pump();
      await tester.tap(find.text("Reset").first);
      await settle(tester);
      expect(Settings.get(SettingKeys.audioEchoLevel), 0);
      // The other group keeps its value
      expect(Settings.get(SettingKeys.crossfadeDuration), 8);

      await tester.ensureVisible(find.text("Reset").last);
      await tester.pump();
      await tester.tap(find.text("Reset").last);
      await settle(tester);
      expect(Settings.get(SettingKeys.crossfadeDuration), 3);
    });
  });
}
