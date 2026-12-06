import "dart:io";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/inspector/event_inspector.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";

import "../model/model_fixtures.dart";
import "inspector_harness.dart";

// Renders the inspector to PNGs under build/storyboard_inspector/ for a look
// by eye. It only runs with STORYBOARD_SCREENSHOTS=1, so a normal test run
// writes nothing.
void main() {
  final isEnabled = Platform.environment["STORYBOARD_SCREENSHOTS"] == "1";
  final directory = Directory("build/storyboard_inspector");

  Future<void> loadFonts() async {
    final loader = FontLoader("Roboto");
    for (final file in ["Regular", "Medium", "Bold"]) {
      final data = await File("assets/fonts/roboto/Roboto-$file.ttf")
          .readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(data)));
    }
    await loader.load();
  }

  Future<void> capture(
    WidgetTester tester,
    String name, {
    required Widget Function(SessionFixture fixture) build,
    required SessionFixture fixture,
    required double width,
    required double height,
    required bool isMobile,
    void Function(SessionFixture fixture)? prepare,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    prepare?.call(fixture);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: harness(
          build(fixture),
          width: width,
          height: height,
          isMobile: isMobile,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await directory.create(recursive: true);
      await File("${directory.path}/$name.png")
          .writeAsBytes(bytes!.buffer.asUint8List());
    });
    fixture.session.dispose();
  }

  SessionFixture fixture() => makeSession([
    ev(
      61000,
      65000,
      data: {
        "text": "Glass Orchard",
        "fontSize": 72,
        "font": "Arial",
        "color": [255, 128, 0, 255],
        "x": 960,
      },
    ),
    ev(70000, 72000, data: {"text": "Second line", "fontSize": 72}),
  ], bpm: 128);

  void select(SessionFixture fixture, {bool both = false}) {
    final state = fixture.session.state;
    state.select(
      both
          ? EditorSelection(
              ids: {idAt(state, 0), idAt(state, 1)},
              primary: idAt(state, 0),
            )
          : EditorSelection.only(idAt(state, 0)),
    );
  }

  setUpAll(() async {
    if (isEnabled) await loadFonts();
  });

  final cases = <({String name, double width, bool mobile, int mode})>[
    (name: "desktop_text_event", width: 340, mobile: false, mode: 0),
    (name: "desktop_settings", width: 340, mobile: false, mode: 1),
    (name: "desktop_multi", width: 340, mobile: false, mode: 2),
    (name: "mobile_text_event", width: 412, mobile: true, mode: 0),
    (name: "mobile_settings", width: 412, mobile: true, mode: 1),
  ];
  for (final item in cases) {
    testWidgets(
      "screenshot ${item.name}",
      (tester) => capture(
        tester,
        item.name,
        fixture: fixture(),
        build: (fixture) =>
            EventInspector(session: fixture.session, isTouch: item.mobile),
        width: item.width,
        height: item.mobile ? 1700 : 1250,
        isMobile: item.mobile,
        prepare: (fixture) {
          if (item.mode == 0) select(fixture);
          if (item.mode == 2) select(fixture, both: true);
        },
      ),
      skip: !isEnabled,
    );
  }
}
