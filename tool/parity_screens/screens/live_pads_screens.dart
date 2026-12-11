import "dart:async";

import "package:toxen/components/live_pads/live_pads_editor.dart";
import "package:toxen/toxen/storyboard/live/live_pad.dart";

import "../parity_screen.dart";

/// Setups of the Live pads screens, by screen id.
///
/// Live mode is on with two pads held: the laser fan and the corners, held
/// so they still run when the frame is taken. Toxen3 has no Live pads, so
/// these screens have no reference side.
final Map<String, ParitySetUp> livePadsScreens = {
  "x-live-pads": _holdTwoPads,
  "m-live-pads": _holdTwoPads,
  "x-live-pads-editor": (context) async {
    final controller = context.services.livePads..open();
    unawaited(showLivePadsEditor(context.context, controller));
    await context.settle();
  },
};

Future<void> _holdTwoPads(ParityContext context) async {
  final controller = context.services.livePads..open();
  final pads = controller.layout.pads;
  controller.live
    ..padDown(pads[1].copyWith(mode: LivePadMode.hold))
    ..padDown(pads[6]);
  await context.settle();
}
