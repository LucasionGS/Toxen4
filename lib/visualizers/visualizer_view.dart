import "package:flutter/widgets.dart";

import "visualizer_input.dart";

/// Draws the visualizer style in [settings] over its whole area, pulling the
/// spectrum from [input] every frame.
///
/// Per-frame data never goes through widget state: a ticker repaints the
/// painter, which reads [input] itself.
class VisualizerView extends StatefulWidget {
  /// Creates a view that reads [input] and draws with [settings].
  const VisualizerView({
    super.key,
    required this.input,
    required this.settings,
  });

  /// Where the spectrum and song time come from.
  final VisualizerInput input;

  /// Style and look of the visualizer.
  final VisualizerSettings settings;

  @override
  State<VisualizerView> createState() => _VisualizerViewState();
}

class _VisualizerViewState extends State<VisualizerView> {
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
