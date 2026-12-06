import "package:flutter/gestures.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/background/background_stack.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/storyboard_editor/layouts/storyboard_preview.dart";

import "../mobile/mobile_player_harness.dart";

void main() {
  late ToxenServices services;

  setUp(() async {
    services = await createTestServices(SpyPlayer());
    services.shell.closePanel();
  });

  Future<void> pumpStack(WidgetTester tester, {required bool isInteractive}) {
    return tester.pumpWidget(
      testApp(
        services,
        BackgroundStack(
          scene: services.background,
          isInteractive: isInteractive,
        ),
      ),
    );
  }

  Future<void> rightClick(WidgetTester tester) async {
    await tester.tapAt(
      tester.getCenter(find.byType(BackgroundStack)),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
  }

  testWidgets("a right click opens the closed panel", (tester) async {
    await pumpStack(tester, isInteractive: true);
    await rightClick(tester);
    expect(services.shell.isPanelOpen, isTrue);
  });

  testWidgets("without interaction, clicks do nothing", (tester) async {
    await pumpStack(tester, isInteractive: false);
    await rightClick(tester);
    expect(services.shell.isPanelOpen, isFalse);
    final detector = tester.widget<GestureDetector>(
      find
          .descendant(
            of: find.byType(BackgroundStack),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(detector.onTap, isNull);
    expect(detector.onSecondaryTap, isNull);
  });

  testWidgets("the storyboard editor's preview ignores clicks", (tester) async {
    await tester.pumpWidget(testApp(services, const StoryboardPreview()));
    final stack = tester.widget<BackgroundStack>(find.byType(BackgroundStack));
    expect(stack.isInteractive, isFalse);
    await rightClick(tester);
    expect(services.shell.isPanelOpen, isFalse);
  });
}
