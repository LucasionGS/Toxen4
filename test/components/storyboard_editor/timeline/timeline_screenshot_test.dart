import "dart:io";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_painter.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_view.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_source.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_theme_data.dart";

import "../model/model_fixtures.dart";
import "timeline_fixtures.dart";

/// Renders the timeline with sample clips into
/// `build/timeline_screenshots/*.png`, for looking at by eye. It writes
/// files, so it runs only with `TIMELINE_SCREENSHOTS=1` set:
///
/// ```sh
/// TIMELINE_SCREENSHOTS=1 flutter test test/components/storyboard_editor/timeline/timeline_screenshot_test.dart
/// ```
void main() {
  final isEnabled = Platform.environment.containsKey("TIMELINE_SCREENSHOTS");
  const folder = "build/timeline_screenshots";

  // Made-up storyboard covering every kind of label
  final events = [
    ev(
      0,
      6000,
      component: "setBackground",
      data: {"background": "images/bg1.jpg"},
    ),
    ev(
      6000,
      14000,
      component: "setBackground",
      data: {"background": "images/night-sky.png"},
    ),
    ev(
      2000,
      5000,
      component: "visualizerColor",
      data: {
        "color": [255, 80, 120, 255],
      },
    ),
    ev(
      5000,
      9000,
      component: "visualizerColorTransition",
      data: {
        "fromColor": [80, 200, 255, 255],
        "toColor": [255, 200, 60, 255],
      },
    ),
    ev(
      9000,
      12500,
      component: "visualizerIntensityTransition",
      data: {"fromIntensity": 0.2, "toIntensity": 0.8},
    ),
    ev(3000, 8000, data: {"text": "Glass Orchard"}),
    ev(6500, 10500, data: {"text": "Chapter two"}),
    ev(4000, 4600, component: "pulse"),
    ev(8000, 8600, component: "pulse"),
    ev(1000, 13000, component: "rainfallEffect", data: {"enabled": true}),
    ev(
      7000,
      11000,
      component: "hueColorTransition",
      data: {
        "fromColor": [255, 0, 80, 255],
        "toColor": [40, 120, 255, 255],
      },
    ),
  ];

  // A made-up waveform: a beat every 500 ms over a slow swell
  WaveformPeaks peaks() {
    final values = Float32List(4000);
    for (var i = 0; i < values.length; i++) {
      final ms = i * 10.0;
      final beat = math.exp(-(ms % 500) / 90);
      final swell = 0.45 + 0.35 * math.sin(ms / 2300);
      values[i] = (swell * (0.35 + 0.65 * beat)).clamp(0, 1).toDouble();
    }
    return WaveformPeaks(msPerPeak: 10, peaks: values);
  }

  Future<void> loadAssets(WidgetTester tester) async {
    await tester.runAsync(() async {
      final roboto = FontLoader("Roboto")
        ..addFont(rootBundle.load("assets/fonts/roboto/Roboto-Regular.ttf"))
        ..addFont(rootBundle.load("assets/fonts/roboto/Roboto-Medium.ttf"))
        ..addFont(rootBundle.load("assets/fonts/roboto/Roboto-Bold.ttf"));
      await roboto.load();
      await TimelineIcons.shared.preload([
        for (final category in ComponentCategory.values) category.icon,
        "plus",
      ]);
    });
  }

  Future<void> capture(
    WidgetTester tester, {
    required TimelineInput input,
    required Size size,
    required double msPerPx,
    required String name,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadAssets(tester);

      final host = FakeTimelineHost()..position = ms(5200);
      late StoryboardEditorSession session;
      await tester.runAsync(() async {
        session = await loadedSession(
          host,
          events,
          waveform: FakeWaveform(peaks()),
        );
      });
      addTearDown(session.dispose);
      final state = session.state;
      state.viewport.zoomBy(msPerPx / state.viewport.msPerPx, anchorX: 0);
      final text = state.document.events.firstWhere(
        (event) => event.event.data["text"] == "Glass Orchard",
      );
      state.select(EditorSelection.only(text.id));

      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: toxenThemeData(ToxenColors.defaults),
          home: Material(
            color: ToxenColors.defaults.secondaryBg,
            child: RepaintBoundary(
              key: boundary,
              child: TimelineView(
                session: session,
                input: input,
                pickComponent: (context) async => null,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        await Directory(folder).create(recursive: true);
        await File("$folder/$name.png")
            .writeAsBytes(bytes!.buffer.asUint8List());
      });
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets("desktop", skip: !isEnabled, (tester) async {
    await capture(
      tester,
      input: TimelineInput.mouse,
      size: const Size(1168, 360),
      msPerPx: 14,
      name: "desktop",
    );
  });

  testWidgets("touch", skip: !isEnabled, (tester) async {
    await capture(
      tester,
      input: TimelineInput.touch,
      size: const Size(420, 560),
      msPerPx: 25,
      name: "touch",
    );
  });
}
