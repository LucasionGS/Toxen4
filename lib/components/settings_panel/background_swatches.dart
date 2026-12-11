import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_swatch_row.dart";
import "../../toxen/backgrounds.dart";
import "../../toxen/theme/image_palette.dart";
import "../shell/toxen_scope.dart";

/// The colours of a background image as swatches to click, for the colour
/// inputs of the visualizer colour (`TODO-04`): the colour a visualizer
/// would take first, then the image's main colours.
///
/// Draws nothing while the colours load or when the image has none (a video,
/// no background, a failed decode). Reads the scene with
/// `ToxenScope.of(context)`.
class BackgroundSwatches extends StatefulWidget {
  /// Shows the colours of the background on screen now, following it as the
  /// song changes.
  const BackgroundSwatches.shown({
    super.key,
    required this.onPicked,
    this.selected,
  }) : source = null;

  /// Shows the colours of [source], sampled when first asked for.
  const BackgroundSwatches.of(
    BackgroundSource this.source, {
    super.key,
    required this.onPicked,
    this.selected,
  });

  /// The image to sample, or null for the one on screen.
  final BackgroundSource? source;

  /// Called with the clicked colour.
  final ValueChanged<Color> onPicked;

  /// The colour in use, whose swatch is ringed.
  final Color? selected;

  @override
  State<BackgroundSwatches> createState() => _BackgroundSwatchesState();
}

class _BackgroundSwatchesState extends State<BackgroundSwatches> {
  Future<ImagePalette?>? _future;
  String? _futureKey;

  /// The colours to offer: [ImagePalette.vibrant] first, then the swatches.
  static List<Color> _colorsOf(ImagePalette? palette) {
    if (palette == null) return const [];
    final vibrant = palette.vibrant;
    return [
      for (final color in [?vibrant, ...palette.swatches])
        Color.fromARGB(255, color.red, color.green, color.blue),
    ];
  }

  Widget _row(ImagePalette? palette) {
    final colors = _colorsOf(palette);
    if (colors.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: ToxenSwatchRow(
        label: "Colors of the background",
        colors: colors,
        selected: widget.selected,
        onPicked: widget.onPicked,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scene = ToxenScope.of(context).background;
    final source = widget.source;
    if (source == null) {
      return ValueListenableBuilder<ImagePalette?>(
        valueListenable: scene.palette,
        builder: (context, palette, _) => _row(palette),
      );
    }
    if (_futureKey != source.key) {
      _futureKey = source.key;
      _future = scene.paletteOf(source);
    }
    return FutureBuilder<ImagePalette?>(
      future: _future,
      builder: (context, snapshot) => _row(snapshot.data),
    );
  }
}
