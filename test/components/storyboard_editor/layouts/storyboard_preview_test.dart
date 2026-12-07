import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/storyboard_editor/layouts/preview_handles.dart";
import "package:toxen/components/storyboard_editor/layouts/storyboard_preview.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";

import "../../mobile/mobile_player_harness.dart";
import "../inspector/inspector_harness.dart";
import "../model/model_fixtures.dart";

void main() {
  late ToxenServices services;

  // Made outside the test's fake clock, as the background tests do, so its
  // timers aren't left pending
  setUp(() async {
    services = await createTestServices(SpyPlayer());
    services.shell.closePanel();
  });

  testWidgets("the real preview shows the handles of the selected event", (
    tester,
  ) async {
    final fixture = makeSession([
      ev(
        0,
        4000,
        component: "laser",
        data: {
          ...ComponentCatalog.defaultData("laser"),
          "projector": [0.5, 0.9],
        },
      ),
    ]);
    addTearDown(fixture.session.dispose);
    final state = fixture.session.state;
    await tester.pumpWidget(
      testApp(services, StoryboardPreview(session: fixture.session)),
    );
    expect(find.text("Projector"), findsNothing);
    state.select(EditorSelection(ids: {idAt(state, 0)}));
    await tester.pump();
    expect(find.text("Projector"), findsOneWidget);
    expect(find.byType(PreviewHandles), findsOneWidget);

    // Drag the projector by a tenth of the preview's width to the left
    final rect = tester.getRect(find.byType(AspectRatio));
    await tester.dragFrom(
      rect.topLeft + Offset(rect.width * 0.5, rect.height * 0.9),
      Offset(-rect.width * 0.1, 0),
    );
    await tester.pump();
    final projector = state.document.events[0].event.data["projector"]! as List;
    expect(projector[0], closeTo(0.4, 0.002));
    expect(projector[1], 0.9);
    state.undo();
    expect(state.document.events[0].event.data["projector"], [0.5, 0.9]);
  });
  testWidgets("a handle on the bottom edge can be grabbed below the edge", (
    tester,
  ) async {
    final fixture = makeSession([
      ev(
        0,
        4000,
        component: "laser",
        data: ComponentCatalog.defaultData("laser"),
      ),
    ]);
    addTearDown(fixture.session.dispose);
    final state = fixture.session.state;
    await tester.pumpWidget(
      testApp(services, StoryboardPreview(session: fixture.session)),
    );
    state.select(EditorSelection(ids: {idAt(state, 0)}));
    await tester.pump();

    // The default projector is at the bottom centre. Its hit box reaches
    // 14 px below the edge, so 8 px below grabs it
    final rect = tester.getRect(find.byType(AspectRatio));
    await tester.dragFrom(
      rect.bottomCenter + const Offset(0, 8),
      Offset(-rect.width * 0.1, 0),
    );
    await tester.pump();
    final projector = state.document.events[0].event.data["projector"]! as List;
    expect(projector[0], closeTo(0.4, 0.002));
    expect(projector[1], 1.0);
  });
}
