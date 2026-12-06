import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/about/about_section.dart";
import "package:toxen/components/settings_panel/settings_tab_view.dart";
import "package:toxen/components/settings_panel/settings_tabs.dart";
import "package:toxen/theme/kit/section_header.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/settings.dart";

import "../../theme/kit_harness.dart";

/// The number of distinct rows the texts of [labels] sit on.
int rowCount(WidgetTester tester, Iterable<String> labels) => {
  for (final label in labels)
    tester.getTopLeft(find.text(label).first).dy.round(),
}.length;

void main() {
  setUpAll(loadRoboto);

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
  });

  group("AboutSection", () {
    testWidgets("has the section header and shows the figures as cards", (
      tester,
    ) async {
      await pumpKit(
        tester,
        const SizedBox(height: 700, child: AboutSection()),
        width: 426,
      );
      expect(find.byType(SectionHeader), findsOneWidget);
      for (final label in [
        "Times launched",
        "Total tracks",
        "Tracks played",
        "Time played",
        "Total track duration",
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets("keeps its four tabs in one row at the panel width", (
      tester,
    ) async {
      await pumpKit(
        tester,
        const SizedBox(height: 700, child: AboutSection()),
        width: 426,
      );
      expect(
        rowCount(tester, [
          "Statistics",
          "Technical Details",
          "Credits",
          "Dependencies",
        ]),
        1,
      );
    });
  });

  group("SettingsTabView", () {
    testWidgets("dense tabs fit the Settings tabs in two rows", (tester) async {
      await pumpKit(
        tester,
        SizedBox(
          height: 700,
          child: SingleChildScrollView(
            child: SettingsTabView(
              tabs: [
                for (final tab in settingsTabs)
                  SettingsTab(
                    id: tab.id,
                    title: tab.title,
                    builder: (context) => const SizedBox.shrink(),
                  ),
              ],
              selectedId: "general",
              onSelected: (_) {},
              dense: true,
            ),
          ),
        ),
        width: 426,
      );
      final rows = rowCount(tester, [
        for (final tab in settingsTabs) tab.title,
      ]);
      expect(rows, lessThanOrEqualTo(2));
    });
  });
}
