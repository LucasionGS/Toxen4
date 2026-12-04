import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/shortcuts/shortcut_activators.dart";
import "package:toxen/components/shortcuts/toxen_shortcuts.dart";

/// A key-down event for [key], as the focus system would deliver it.
KeyDownEvent _down(LogicalKeyboardKey key, PhysicalKeyboardKey physical) =>
    KeyDownEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group("registry", () {
    test("every id is unique", () {
      final ids = toxenShortcuts.map((shortcut) => shortcut.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    test("covers the Phase 4 rows", () {
      for (final id in [
        "KEY-01",
        "KEY-02",
        "KEY-05",
        "KEY-06",
        "KEY-07",
        "KEY-08",
        "KEY-09",
        "KEY-10",
        "KEY-11",
        "KEY-12",
        "KEY-14",
        "KEY-15",
      ]) {
        expect(toxenShortcutById(id), isNotNull, reason: id);
      }
      expect(toxenShortcutById("KEY-13"), isNull);
      expect(toxenShortcutById("KEY-16"), isNull);
    });

    test("has no two shortcuts on one key combination", () {
      expect(findShortcutConflicts(toxenShortcuts, isMac: false), isEmpty);
      expect(findShortcutConflicts(toxenShortcuts, isMac: true), isEmpty);
    });

    test("only Space and Esc ignore text fields", () {
      final ignoring = [
        for (final shortcut in toxenShortcuts)
          if (shortcut.ignoresTextInput) shortcut.id,
      ];
      expect(ignoring, unorderedEquals(["KEY-05", "KEY-06"]));
    });
  });

  group("conflicts", () {
    ToxenShortcut shortcut(String id, SingleActivator activator) =>
        ToxenShortcut(id: id, label: id, activators: [activator], run: (_) {});

    test("same key and modifiers conflict", () {
      final conflicts = findShortcutConflicts([
        shortcut(
          "a",
          const SingleActivator(LogicalKeyboardKey.keyF, control: true),
        ),
        shortcut(
          "b",
          const SingleActivator(LogicalKeyboardKey.keyF, control: true),
        ),
      ], isMac: false);
      expect(conflicts, [("a", "b")]);
    });

    test("an extra modifier doesn't conflict", () {
      final conflicts = findShortcutConflicts([
        shortcut(
          "a",
          const SingleActivator(LogicalKeyboardKey.keyF, control: true),
        ),
        shortcut(
          "b",
          const SingleActivator(
            LogicalKeyboardKey.keyF,
            control: true,
            shift: true,
          ),
        ),
      ], isMac: false);
      expect(conflicts, isEmpty);
    });

    test("Ctrl and Cmd on one key conflict on macOS only", () {
      final shortcuts = [
        shortcut(
          "a",
          const SingleActivator(LogicalKeyboardKey.keyF, control: true),
        ),
        shortcut(
          "b",
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true),
        ),
      ];
      expect(findShortcutConflicts(shortcuts, isMac: false), isEmpty);
      expect(findShortcutConflicts(shortcuts, isMac: true), [("a", "b")]);
    });
  });

  group("platformActivator", () {
    const ctrlShiftT = SingleActivator(
      LogicalKeyboardKey.keyT,
      control: true,
      shift: true,
    );

    test("keeps Ctrl on Linux and Windows", () {
      final activator = platformActivator(ctrlShiftT, isMac: false);
      expect(activator.control, isTrue);
      expect(activator.meta, isFalse);
      expect(activator.shift, isTrue);
    });

    test("turns Ctrl into Cmd on macOS", () {
      final activator = platformActivator(ctrlShiftT, isMac: true);
      expect(activator.control, isFalse);
      expect(activator.meta, isTrue);
      expect(activator.shift, isTrue);
    });

    test("doesn't repeat while the keys are held", () {
      expect(
        platformActivator(ctrlShiftT, isMac: false).includeRepeats,
        isFalse,
      );
    });
  });

  group("labels", () {
    String label(String id, {bool isMac = false}) =>
        shortcutLabelText(toxenShortcutById(id)!, isMac: isMac);

    test("name the keys as the app menu shows them", () {
      expect(label("KEY-05"), "Esc");
      expect(label("KEY-06"), "Space");
      expect(label("KEY-07"), "Ctrl+M");
      expect(label("KEY-11"), "Ctrl+Shift+T");
      expect(label("KEY-14"), "F11");
      expect(label("KEY-15"), "Ctrl+F11");
    });

    test("say Cmd on macOS", () {
      expect(label("KEY-12", isMac: true), "Cmd+Shift+S");
    });
  });

  group("modifier matching", () {
    tearDown(() async {
      await simulateKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await simulateKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    });

    bool accepts(
      String id,
      LogicalKeyboardKey key,
      PhysicalKeyboardKey physical,
    ) {
      final event = _down(key, physical);
      return toxenShortcutById(id)!.activators.any(
        (activator) => platformActivator(
          activator,
          isMac: false,
        ).accepts(event, HardwareKeyboard.instance),
      );
    }

    test("Ctrl+F is KEY-01 and not KEY-02", () async {
      await simulateKeyDownEvent(LogicalKeyboardKey.controlLeft);
      expect(
        accepts("KEY-01", LogicalKeyboardKey.keyF, PhysicalKeyboardKey.keyF),
        isTrue,
      );
      expect(
        accepts("KEY-02", LogicalKeyboardKey.keyF, PhysicalKeyboardKey.keyF),
        isFalse,
      );
    });

    test("Ctrl+Shift+F is KEY-02 and not KEY-01", () async {
      await simulateKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await simulateKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      expect(
        accepts("KEY-02", LogicalKeyboardKey.keyF, PhysicalKeyboardKey.keyF),
        isTrue,
      );
      expect(
        accepts("KEY-01", LogicalKeyboardKey.keyF, PhysicalKeyboardKey.keyF),
        isFalse,
      );
    });

    test("F11 and Ctrl+F11 are different shortcuts", () async {
      expect(
        accepts("KEY-14", LogicalKeyboardKey.f11, PhysicalKeyboardKey.f11),
        isTrue,
      );
      expect(
        accepts("KEY-15", LogicalKeyboardKey.f11, PhysicalKeyboardKey.f11),
        isFalse,
      );
      await simulateKeyDownEvent(LogicalKeyboardKey.controlLeft);
      expect(
        accepts("KEY-14", LogicalKeyboardKey.f11, PhysicalKeyboardKey.f11),
        isFalse,
      );
      expect(
        accepts("KEY-15", LogicalKeyboardKey.f11, PhysicalKeyboardKey.f11),
        isTrue,
      );
    });

    test("Space and Esc need no modifier", () async {
      expect(
        accepts("KEY-06", LogicalKeyboardKey.space, PhysicalKeyboardKey.space),
        isTrue,
      );
      expect(
        accepts(
          "KEY-05",
          LogicalKeyboardKey.escape,
          PhysicalKeyboardKey.escape,
        ),
        isTrue,
      );
      await simulateKeyDownEvent(LogicalKeyboardKey.controlLeft);
      expect(
        accepts("KEY-06", LogicalKeyboardKey.space, PhysicalKeyboardKey.space),
        isFalse,
      );
    });
  });
}
