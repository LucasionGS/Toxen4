import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

/// A tall window, so a page and its dialogs fit without scrolling.
void useTallWindow(WidgetTester tester, {Size size = const Size(900, 1800)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Mounts [child] in a scrolling page, like a sidepanel section.
Future<void> pumpPage(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

/// Lets requests answer and animations finish. Call it inside
/// `tester.runAsync`: the HTTP client's timeouts don't run on the fake clock.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await Future<void>.delayed(const Duration(milliseconds: 30));
  await tester.pump(const Duration(milliseconds: 400));
  await Future<void>.delayed(const Duration(milliseconds: 30));
  await tester.pump(const Duration(milliseconds: 400));
}

/// Scrolls [finder] into view and taps it.
Future<void> tapText(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}
