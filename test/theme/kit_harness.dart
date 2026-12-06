import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/toxen_press_focus.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_layout_scope.dart";
import "package:toxen/theme/toxen_motion_scope.dart";
import "package:toxen/theme/toxen_theme_data.dart";

/// Loads the bundled Roboto, so text measures as it does in the app instead
/// of as the test font's wide boxes. Call from `setUpAll`.
Future<void> loadRoboto() async {
  final loader = FontLoader("Roboto");
  for (final file in ["Regular", "Medium", "Bold"]) {
    final data = await File("assets/fonts/roboto/Roboto-$file.ttf")
        .readAsBytes();
    loader.addFont(Future.value(ByteData.sublistView(data)));
  }
  await loader.load();
}

/// Pumps [child] in a Toxen-themed app, top left, [width] px wide.
///
/// [mobile] picks the touch layout and [reducedMotion] the low performance
/// mode.
Future<void> pumpKit(
  WidgetTester tester,
  Widget child, {
  double width = 400,
  bool mobile = false,
  bool reducedMotion = false,
}) async {
  tester.view.physicalSize = Size(width + 40, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: toxenThemeData(ToxenColors.defaults),
      home: ToxenLayoutScope(
        isMobile: mobile,
        child: ToxenMotionScope(
          reduced: reducedMotion,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Whether any [ToxenFocusRing] is drawing its ring.
bool isRingShown(WidgetTester tester) => tester
    .widgetList<ToxenFocusRing>(find.byType(ToxenFocusRing))
    .any((ring) => ring.focused);

/// Moves keyboard focus to the next control, as Tab does.
Future<void> pressTab(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
}
