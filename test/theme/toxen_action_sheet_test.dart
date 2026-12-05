import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/toxen_action_sheet.dart";
import "package:toxen/theme/kit/toxen_button.dart";
import "package:toxen/theme/toxen_layout_scope.dart";
import "package:toxen/theme/toxen_theme_scope.dart";

void main() {
  /// Opens a sheet of two actions in the phone layout, with the system
  /// font scaled by [textScale].
  Future<void> openSheet(WidgetTester tester, double textScale) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: ToxenThemeScope(
            child: ToxenLayoutScope(isMobile: true, child: navigator!),
          ),
        ),
        home: Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => showToxenActionSheet<int>(
                context,
                title: "Song",
                actions: const [
                  ToxenActionSheetAction(
                    label: "Manage playlists",
                    value: 1,
                    icon: "playlist",
                  ),
                  ToxenActionSheetAction(label: "Delete...", value: 2),
                ],
              ),
              child: const Text("open"),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text("open"));
    await tester.pumpAndSettle();
  }

  for (final scale in [1.0, 1.3, 1.6]) {
    testWidgets("buttons hold their whole label at text scale $scale", (
      tester,
    ) async {
      await openSheet(tester, scale);
      for (final label in ["Manage playlists", "Delete..."]) {
        final button = tester.getRect(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(ToxenButton),
          ),
        );
        final text = tester.getRect(find.text(label));
        // A squeezed label lays out shorter than its line and is clipped
        expect(text.height, greaterThanOrEqualTo(14 * scale), reason: label);
        expect(text.top, greaterThan(button.top), reason: label);
        expect(text.bottom, lessThan(button.bottom), reason: label);
        // The mobile padding stays around the label
        expect(button.height, greaterThanOrEqualTo(text.height + 28));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
