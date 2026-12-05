// Scripted run of the app shortcuts (`KEY-*`): sends real key events through
// Flutter's focus system into `ShortcutsHost` and prints, for each key, whether
// it fired and what state it left.
//
//   flutter test tool/shortcut_check/shortcut_check.dart
//
// Nothing here touches a window, audio or the user's data: the player uses the
// parity harness's silent engine, app data is in memory, and the window
// controller is never initialised, so it only keeps its own state.
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shortcuts/shortcuts_host.dart";
import "package:toxen/components/shortcuts/toxen_shortcuts.dart";
import "package:toxen/toxen/import/toxen3_importer.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/desktop_window_controller.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";
import "package:toxen/toxen/platform/window_controller.dart";

import "../parity_screens/silent_audio_engine.dart";

/// The parts of [ToxenPlatform] the shortcuts read; everything else throws.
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
  bool get canOpenFileManager => false;

  @override
  Stream<List<PickedFile>> get fileDrops => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError("${invocation.memberName} isn't used here.");
}

void main() {
  testWidgets("scripted shortcut run", (tester) async {
    final platform = _CheckPlatform();
    final player = MusicPlayerController(
      engine: SilentAudioEngine(Uint8List(0)),
      mediaTools: const NoMediaTools(),
    );
    final services = ToxenServices.create(
      platform: platform,
      player: player,
      importer: Toxen3Importer(platform),
    );

    final fired = <String>[];
    final logged = [
      for (final shortcut in toxenShortcuts)
        ToxenShortcut(
          id: shortcut.id,
          label: shortcut.label,
          activators: shortcut.activators,
          isAvailable: shortcut.isAvailable,
          ignoresTextInput: shortcut.ignoresTextInput,
          run: (services) {
            fired.add(shortcut.id);
            shortcut.run(services);
          },
        ),
    ];
    final field = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: ToxenScope(
          services: services,
          child: ShortcutsHost(
            shortcuts: logged,
            child: Material(child: TextField(focusNode: field)),
          ),
        ),
      ),
    );
    await tester.pump();

    String state() {
      final window = platform.window;
      final toasts = Notify.notifications.value.map((n) => n.message);
      return "panel=${services.shell.isPanelOpen ? services.shell.section : "closed"} "
          "request=${services.shell.requests.value?.name ?? "-"} "
          "fullscreen=${window.isFullscreen} mini=${window.isMiniplayer} "
          "toasts=[${toasts.join("; ")}]";
    }

    Future<void> press(
      String name,
      LogicalKeyboardKey key, {
      bool ctrl = false,
      bool shift = false,
    }) async {
      fired.clear();
      if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 50));
      // ignore: avoid_print
      print(
        "${name.padRight(22)} "
        "fired=${(fired.isEmpty ? "-" : fired.join(",")).padRight(20)} "
        "${state()}",
      );
    }

    // ignore: avoid_print
    print("--- focus on the page ---");
    await press("Esc", LogicalKeyboardKey.escape);
    await press("Esc", LogicalKeyboardKey.escape);
    await press("Ctrl+M", LogicalKeyboardKey.keyM, ctrl: true);
    await press("Ctrl+P", LogicalKeyboardKey.keyP, ctrl: true);
    await press("Ctrl+S", LogicalKeyboardKey.keyS, ctrl: true);
    await press("Ctrl+E (no song)", LogicalKeyboardKey.keyE, ctrl: true);
    await press("Ctrl+F", LogicalKeyboardKey.keyF, ctrl: true);
    await press(
      "Ctrl+Shift+F",
      LogicalKeyboardKey.keyF,
      ctrl: true,
      shift: true,
    );
    await press("Space", LogicalKeyboardKey.space);
    await press(
      "Ctrl+Shift+T",
      LogicalKeyboardKey.keyT,
      ctrl: true,
      shift: true,
    );
    await press(
      "Ctrl+Shift+S",
      LogicalKeyboardKey.keyS,
      ctrl: true,
      shift: true,
    );
    await press("F11", LogicalKeyboardKey.f11);
    await press("Ctrl+F11 (from fs)", LogicalKeyboardKey.f11, ctrl: true);
    await press("F11 (from mini)", LogicalKeyboardKey.f11);
    await press("Ctrl+F11", LogicalKeyboardKey.f11, ctrl: true);
    await press("Ctrl+F11", LogicalKeyboardKey.f11, ctrl: true);
    await press("Media play/pause", LogicalKeyboardKey.mediaPlayPause);
    await press("Ctrl+Q (unbound)", LogicalKeyboardKey.keyQ, ctrl: true);

    // ignore: avoid_print
    print("--- text field focused ---");
    field.requestFocus();
    await tester.pump();
    await press("Space in field", LogicalKeyboardKey.space);
    await press("Esc in field", LogicalKeyboardKey.escape);
    await press("Ctrl+M in field", LogicalKeyboardKey.keyM, ctrl: true);
    await press("Ctrl+F in field", LogicalKeyboardKey.keyF, ctrl: true);

    // ignore: avoid_print
    print("--- field unfocused again ---");
    field.unfocus();
    await tester.pump();
    await tester.pump();
    await press("Space", LogicalKeyboardKey.space);
    await press("Esc", LogicalKeyboardKey.escape);

    // Let the toasts expire and free the player's timers
    await tester.pump(Notify.defaultDuration);
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    player.dispose();
  });
}
