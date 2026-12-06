import "dart:ui" show Tristate;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/expandable.dart";
import "package:toxen/theme/kit/section_group.dart";
import "package:toxen/theme/kit/toxen_checkbox.dart";
import "package:toxen/theme/kit/toxen_icon_button.dart";
import "package:toxen/theme/kit/toxen_interactive.dart";
import "package:toxen/theme/kit/toxen_list_input.dart";
import "package:toxen/theme/kit/toxen_press_focus.dart";
import "package:toxen/theme/kit/toxen_segmented.dart";
import "package:toxen/theme/kit/toxen_tabs.dart";
import "package:toxen/theme/toxen_metrics.dart";

import "kit_harness.dart";

void main() {
  group("ToxenPressEffect", () {
    Widget pressable() => ToxenInteractive(
      onTap: () {},
      builder: (context, state) => ToxenPressEffect(
        pressed: state.pressed,
        child: const SizedBox(width: 100, height: 40),
      ),
    );

    double scaleOf(WidgetTester tester) =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

    double washOf(WidgetTester tester) =>
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

    testWidgets("shrinks and washes while pressed, then restores", (
      tester,
    ) async {
      await pumpKit(tester, pressable());
      expect(scaleOf(tester), 1);
      expect(washOf(tester), 0);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ToxenPressEffect)),
      );
      await tester.pump(ToxenMetrics.fast);
      expect(scaleOf(tester), ToxenPressEffect.defaultScale);
      expect(washOf(tester), 1);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(scaleOf(tester), 1);
      expect(washOf(tester), 0);
    });

    testWidgets("skips the scale, and animates nothing, in reduced motion", (
      tester,
    ) async {
      await pumpKit(tester, pressable(), reducedMotion: true);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ToxenPressEffect)),
      );
      await tester.pump();
      expect(scaleOf(tester), 1);
      expect(washOf(tester), 1);
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).duration,
        Duration.zero,
      );
      await gesture.up();
    });

    testWidgets("follows the platform's disable-animations flag", (
      tester,
    ) async {
      await pumpKit(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: pressable(),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ToxenPressEffect)),
      );
      await tester.pump();
      expect(scaleOf(tester), 1);
      await gesture.up();
    });

    testWidgets("does nothing when disabled", (tester) async {
      await pumpKit(
        tester,
        const ToxenPressEffect(
          pressed: true,
          enabled: false,
          child: SizedBox(width: 100, height: 40),
        ),
      );
      expect(find.byType(AnimatedScale), findsNothing);
    });
  });

  group("focus ring", () {
    final cases = <String, Widget Function()>{
      "ToxenTabs": () => ToxenTabs(
        tabs: const [
          ToxenTab(label: "One"),
          ToxenTab(label: "Two"),
        ],
        selectedIndex: 0,
        onChanged: (_) {},
      ),
      "ToxenSegmented": () => ToxenSegmented<int>(
        segments: const [
          ToxenSegment(value: 1, label: "One"),
          ToxenSegment(value: 2, label: "Two"),
        ],
        value: 1,
        onChanged: (_) {},
      ),
      "Expandable": () => const Expandable(title: "Title", child: Text("x")),
      "SectionGroup": () => const SectionGroup(
        title: "Group",
        collapsible: true,
        child: Text("x"),
      ),
      "ToxenListInput": () =>
          ToxenListInput(values: const ["a"], onChanged: (_) {}),
      "ToxenIconButton": () => ToxenIconButton(icon: "plus", onPressed: () {}),
      "ToxenCheckbox": () =>
          ToxenCheckbox(value: false, onChanged: (_) {}, label: "Check"),
    };
    for (final entry in cases.entries) {
      testWidgets("${entry.key} draws it for keyboard focus only", (
        tester,
      ) async {
        await pumpKit(tester, entry.value());
        expect(isRingShown(tester), isFalse);
        // A tap is pointer input: no ring
        await tester.tap(find.byType(ToxenInteractive).first);
        await tester.pumpAndSettle();
        expect(isRingShown(tester), isFalse);
        // Tab may land on a text field before the control
        for (var i = 0; i < 4 && !isRingShown(tester); i++) {
          await pressTab(tester);
        }
        expect(isRingShown(tester), isTrue);
      });
    }
  });

  group("semantics", () {
    Tristate selectedOf(WidgetTester tester, String label) => tester
        .getSemantics(find.bySemanticsLabel(RegExp(label)))
        .getSemanticsData()
        .flagsCollection
        .isSelected;

    testWidgets("tabs and segments report which one is selected", (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        Column(
          children: [
            ToxenTabs(
              tabs: const [
                ToxenTab(label: "Alpha"),
                ToxenTab(label: "Beta"),
              ],
              selectedIndex: 1,
              onChanged: (_) {},
            ),
            ToxenSegmented<int>(
              segments: const [
                ToxenSegment(value: 1, label: "Left"),
                ToxenSegment(value: 2, label: "Right"),
              ],
              value: 1,
              onChanged: (_) {},
            ),
          ],
        ),
      );
      expect(selectedOf(tester, "Alpha"), Tristate.isFalse);
      expect(selectedOf(tester, "Beta"), Tristate.isTrue);
      expect(selectedOf(tester, "Left"), Tristate.isTrue);
      expect(selectedOf(tester, "Right"), Tristate.isFalse);
      handle.dispose();
    });

    testWidgets("ToxenInteractive passes toggled through", (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        ToxenInteractive(
          onTap: () {},
          semanticsLabel: "Shuffle",
          semanticsToggled: true,
          builder: (context, state) => const SizedBox(width: 40, height: 40),
        ),
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(RegExp("Shuffle")))
            .getSemanticsData()
            .flagsCollection
            .isToggled,
        Tristate.isTrue,
      );
      handle.dispose();
    });
  });

  group("ToxenIconButton hit area", () {
    Widget button({VoidCallback? onPressed}) =>
        ToxenIconButton(icon: "plus", onPressed: onPressed ?? () {});

    Size visualSize(WidgetTester tester) => tester.getSize(
      find.descendant(
        of: find.byType(ToxenIconButton),
        matching: find.byType(AnimatedContainer),
      ),
    );

    testWidgets("is 48 dp on touch layouts, with the visible box unchanged", (
      tester,
    ) async {
      await pumpKit(tester, button(), mobile: true);
      expect(
        tester.getSize(find.byType(ToxenInteractive)),
        const Size.square(ToxenMetrics.touchTarget),
      );
      expect(
        visualSize(tester),
        const Size.square(ToxenIconButton.defaultSize),
      );
    });

    testWidgets("counts a tap in the margin around the box", (tester) async {
      var taps = 0;
      await pumpKit(tester, button(onPressed: () => taps++), mobile: true);
      final origin = tester.getTopLeft(find.byType(ToxenInteractive));
      await tester.tapAt(origin + const Offset(2, 2));
      expect(taps, 1);
    });

    testWidgets("stays 32 dp on desktop", (tester) async {
      await pumpKit(tester, button());
      expect(
        tester.getSize(find.byType(ToxenInteractive)),
        const Size.square(ToxenIconButton.defaultSize),
      );
    });
  });
}
