import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/subtitle_editor/subtitle_timestamp_input.dart";

import "../../theme/kit_harness.dart";

void main() {
  setUpAll(loadRoboto);

  testWidgets("a pasted SRT time with a comma commits its milliseconds", (
    tester,
  ) async {
    Duration? committed;
    await pumpKit(
      tester,
      SubtitleTimestampInput(
        value: Duration.zero,
        onCommit: (time) => committed = time,
      ),
    );
    await tester.tap(find.byType(EditableText));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), "00:01:02,500");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(
      committed,
      const Duration(minutes: 1, seconds: 2, milliseconds: 500),
    );
  });
}
