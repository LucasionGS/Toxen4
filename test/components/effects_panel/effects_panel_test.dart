import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/effects_panel/effects_panel.dart";
import "package:toxen/theme/kit/section_header.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/settings.dart";

import "../../theme/kit_harness.dart";

void main() {
  setUpAll(loadRoboto);

  setUp(() async {
    await Settings.load(MemoryFolderAccess());
  });

  group("EffectsPanel", () {
    testWidgets("has the section header and no second title in its card", (
      tester,
    ) async {
      await pumpKit(tester, const SizedBox(height: 700, child: EffectsPanel()));
      expect(find.byType(SectionHeader), findsOneWidget);
      expect(find.text("Audio Effects"), findsOneWidget);
    });

    testWidgets("shows each slider's value with its unit beside its title", (
      tester,
    ) async {
      Settings.set(SettingKeys.audioReverbLevel, 40);
      Settings.set(SettingKeys.audioBassBoostLevel, 12);
      Settings.set(SettingKeys.crossfadeDuration, 2.5);
      await pumpKit(tester, const SizedBox(height: 700, child: EffectsPanel()));
      expect(find.text("Reverb Level"), findsOneWidget);
      expect(find.text("40%"), findsOneWidget);
      expect(find.text("12dB"), findsOneWidget);
      expect(find.text("2.5s"), findsOneWidget);
    });
  });
}
