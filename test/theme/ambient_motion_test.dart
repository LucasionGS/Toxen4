import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/ambient_motion.dart";
import "package:toxen/theme/kit/section_header.dart";

import "kit_harness.dart";

void main() {
  late ValueNotifier<bool> resting;

  setUp(() => resting = ValueNotifier(false));
  tearDown(() => resting.dispose());

  Future<void> pumpHeader(WidgetTester tester) => pumpKit(
    tester,
    AmbientMotion(
      resting: resting,
      child: const SizedBox(
        height: 400,
        child: CustomScrollView(slivers: [SliverSectionHeader(title: "Music")]),
      ),
    ),
  );

  testWidgets("a header's stripes drift while the app is in use", (
    tester,
  ) async {
    await pumpHeader(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets("they rest while the app is idle, and drift on after", (
    tester,
  ) async {
    await pumpHeader(tester);
    resting.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isFalse);

    resting.value = false;
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets("without a scope, loops always move", (tester) async {
    late bool isOn;
    await pumpKit(
      tester,
      Builder(
        builder: (context) {
          isOn = AmbientMotion.isOn(context);
          return const SizedBox();
        },
      ),
    );
    expect(isOn, isTrue);
  });
}
