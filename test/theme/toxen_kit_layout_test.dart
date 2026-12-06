import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/section_header.dart";
import "package:toxen/theme/kit/toxen_button.dart";
import "package:toxen/theme/kit/toxen_button_group.dart";
import "package:toxen/theme/kit/toxen_empty_state.dart";
import "package:toxen/theme/kit/toxen_segmented.dart";
import "package:toxen/theme/kit/toxen_tabs.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_text_styles.dart";
import "package:toxen/theme/toxen_theme_data.dart";

import "kit_harness.dart";

void main() {
  setUpAll(loadRoboto);

  group("ToxenButton", () {
    const longLabel = "A label that is far too long to fit in this button";

    testWidgets("shows a cut-off label in full in a tooltip", (tester) async {
      await pumpKit(
        tester,
        const SizedBox(width: 120, child: ToxenButton(label: longLabel)),
      );
      // Learnt after layout, so the tooltip comes a frame later
      await tester.pump();
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, longLabel);
    });

    testWidgets("lays out inside IntrinsicWidth, as a toast's actions do", (
      tester,
    ) async {
      await pumpKit(
        tester,
        const Center(
          child: IntrinsicWidth(child: ToxenButton(label: "Undo")),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.text("Undo")).width, greaterThan(10));
    });

    testWidgets("has no tooltip when the label fits", (tester) async {
      await pumpKit(
        tester,
        const SizedBox(width: 300, child: ToxenButton(label: "Save")),
      );
      expect(find.byType(Tooltip), findsNothing);
    });

    testWidgets("has none for a label in an unbounded row either", (
      tester,
    ) async {
      await pumpKit(
        tester,
        const SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [ToxenButton(label: longLabel)]),
        ),
      );
      expect(find.byType(Tooltip), findsNothing);
    });

    testWidgets("shows an explicit tooltip instead", (tester) async {
      await pumpKit(
        tester,
        const SizedBox(
          width: 120,
          child: ToxenButton(label: longLabel, tooltip: "Does the thing"),
        ),
      );
      expect(
        tester.widget<Tooltip>(find.byType(Tooltip)).message,
        "Does the thing",
      );
    });
  });

  group("ToxenButtonGroup", () {
    const labels = ["Alpha button", "Beta button", "Gamma button"];

    Widget group() => ToxenButtonGroup(
      children: [for (final label in labels) ToxenButton(label: label)],
    );

    List<double> tops(WidgetTester tester) =>
        {for (final label in labels) tester.getTopLeft(find.text(label)).dy}
            .toList();

    testWidgets("stays one joined row when the buttons fit", (tester) async {
      await pumpKit(tester, group(), width: 700);
      expect(tops(tester), hasLength(1));
    });

    testWidgets("breaks into rows instead of squeezing the labels", (
      tester,
    ) async {
      await pumpKit(tester, group(), width: 700);
      final natural = [
        for (final label in labels) tester.getSize(find.text(label)).width,
      ];
      await pumpKit(tester, group(), width: 280);
      expect(tops(tester).length, greaterThan(1));
      for (var i = 0; i < labels.length; i++) {
        expect(
          tester.getSize(find.text(labels[i])).width,
          closeTo(natural[i], 0.5),
          reason: labels[i],
        );
      }
      expect(tester.takeException(), isNull);
    });
  });

  group("ToxenTabs dense", () {
    const titles = [
      "General",
      "Sidepanel",
      "Controls",
      "Window",
      "Visuals",
      "Performance",
      "Account",
      "Sync",
      "Integrations",
      "Advanced",
      "Hue",
    ];

    int rows(WidgetTester tester) =>
        {for (final title in titles) tester.getTopLeft(find.text(title)).dy}
            .length;

    Widget tabs({required bool dense}) => ToxenTabs(
      tabs: [for (final title in titles) ToxenTab(label: title)],
      selectedIndex: 0,
      onChanged: (_) {},
      wrap: true,
      dense: dense,
    );

    testWidgets("fits the 11 Settings tabs in two rows at 430 px", (
      tester,
    ) async {
      await pumpKit(tester, tabs(dense: true), width: 430);
      expect(rows(tester), 2);
    });

    testWidgets("the default padding keeps needing more rows", (tester) async {
      await pumpKit(tester, tabs(dense: false), width: 430);
      expect(rows(tester), greaterThan(2));
    });

    testWidgets("dense is shorter on desktop than on touch", (tester) async {
      double height() => tester
          .getSize(
            find
                .descendant(
                  of: find.byType(ToxenTabs),
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          )
          .height;
      await pumpKit(tester, tabs(dense: false), width: 430);
      final normal = height();
      await pumpKit(tester, tabs(dense: true), width: 430);
      await tester.pumpAndSettle();
      final dense = height();
      expect(dense, lessThan(normal));
      await pumpKit(tester, tabs(dense: true), width: 430, mobile: true);
      await tester.pumpAndSettle();
      // The touch layout keeps its 12 px of padding above and below
      expect(height(), greaterThan(dense));
    });
  });

  group("ToxenSegmented", () {
    const segments = [
      ToxenSegment(value: 1, label: "Cover"),
      ToxenSegment(value: 2, label: "Lyrics"),
      ToxenSegment(value: 3, label: "Visualizer"),
    ];

    Widget control() => ToxenSegmented<int>(
      segments: segments,
      value: 1,
      onChanged: (_) {},
      expand: true,
      minSegmentHeight: 48,
    );

    Set<double> fontSizes(WidgetTester tester) => {
      for (final segment in segments)
        tester.widget<Text>(find.text(segment.label)).style!.fontSize!,
    };

    testWidgets("keeps every label at full size when they fit", (tester) async {
      await pumpKit(tester, control(), width: 400);
      expect(fontSizes(tester), {14.0});
    });

    testWidgets("shrinks every label by the same factor when they don't", (
      tester,
    ) async {
      await pumpKit(tester, control(), width: 250);
      final sizes = fontSizes(tester);
      expect(sizes, hasLength(1));
      expect(sizes.single, lessThan(14));
      expect(tester.takeException(), isNull);
      // Fitted: the widest label stays inside its segment
      final box = tester.getRect(find.byType(ToxenSegmented<int>));
      expect(
        tester.getRect(find.text("Visualizer")).right,
        lessThan(box.right),
      );
    });
  });

  group("SectionHeader", () {
    Widget header({required bool compact, Widget? trailing}) => SectionHeader(
      title: "Playlists",
      subtitle: "12 playlists",
      compact: compact,
      trailing: trailing,
      animate: false,
    );

    TextStyle subtitleStyle(WidgetTester tester) =>
        tester.widget<Text>(find.text("12 playlists")).style!;

    testWidgets("compact subtitle is small, muted and medium", (tester) async {
      await pumpKit(tester, header(compact: true));
      final style = subtitleStyle(tester);
      expect(style.fontSize, 14);
      expect(style.fontWeight, FontWeight.w500);
      expect(style.color, ToxenColors.defaults.textMuted);
    });

    testWidgets("regular subtitle stays 20 px bold", (tester) async {
      await pumpKit(tester, header(compact: false));
      final style = subtitleStyle(tester);
      expect(style.fontSize, 20);
      expect(style.fontWeight, FontWeight.w700);
    });

    testWidgets("places the trailing widget beside the title", (tester) async {
      await pumpKit(tester, header(compact: false, trailing: const Text("12")));
      final title = tester.getRect(find.text("Playlists"));
      final trailing = tester.getRect(find.text("12"));
      expect(trailing.left, greaterThanOrEqualTo(title.right));
      expect(trailing.center.dy, closeTo(title.center.dy, 4));
    });
  });

  group("ToxenEmptyState", () {
    testWidgets("shows the icon, title and message", (tester) async {
      await pumpKit(
        tester,
        const SizedBox(
          height: 400,
          child: ToxenEmptyState(
            icon: "plus",
            title: "No songs yet",
            message: "Add a folder to start.",
          ),
        ),
      );
      expect(find.text("No songs yet"), findsOneWidget);
      expect(find.text("Add a folder to start."), findsOneWidget);
      expect(find.byType(ToxenButton), findsNothing);
    });

    testWidgets("calls onAction from its button", (tester) async {
      var calls = 0;
      await pumpKit(
        tester,
        SizedBox(
          height: 400,
          child: ToxenEmptyState(
            title: "No cues",
            actionLabel: "Add first cue",
            actionIcon: "plus",
            onAction: () => calls++,
          ),
        ),
      );
      await tester.tap(find.text("Add first cue"));
      expect(calls, 1);
    });
  });

  group("text tokens", () {
    final text = ToxenTextStyles(colors: ToxenColors.defaults);

    test("caption, overline and mono", () {
      expect(text.caption.fontSize, 12);
      expect(text.overline.fontSize, 11);
      expect(text.overline.letterSpacing, 1);
      expect(text.overline.color, ToxenColors.defaults.textMuted);
      expect(text.mono.fontFamily, ToxenTextStyles.monoFamily);
      expect(text.mono.fontFamilyFallback, contains("monospace"));
    });

    test("overMedia is a soft dark shadow", () {
      expect(ToxenTextStyles.overMedia, isNotEmpty);
      for (final shadow in ToxenTextStyles.overMedia) {
        expect(shadow.blurRadius, greaterThan(0));
        expect(shadow.color.a, lessThan(1));
      }
    });
  });

  group("scrollbar theme", () {
    bool? thumb(Set<WidgetState> states) =>
        toxenThemeData(ToxenColors.defaults).scrollbarTheme.thumbVisibility!
            .resolve(states);

    test("desktop shows the thumb while hovered", () {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(thumb({WidgetState.hovered}), isTrue);
      expect(thumb({}), isFalse);
    });

    test("phones keep the fading thumb", () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(thumb({WidgetState.hovered}), isFalse);
    });
  });
}
