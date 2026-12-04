import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/kit/toxen_slider.dart";
import "../../toxen/json_x.dart";
import "../../toxen/media_formats.dart";
import "../../toxen/song.dart";
import "../../visualizers/visualizer_registry.dart";
import "../../visualizers/visualizer_style_option.dart";

/// Called with the whole `visualizerStyleOptions` map, `{styleId:
/// {optionKey: value}}`, after an option changed.
typedef StyleOptionsChanged = void Function(Map<String, Object?> allOptions);

/// One control per option of a visualizer style: a slider for ranges, a
/// select for booleans (`<Default>`, Yes, No) and fixed choices, and an
/// image select for song images (Toxen3 `VisualizerStyleOptions`; VIS-37).
///
/// Shared by Settings and Edit Song. The widget never changes
/// [allOptions]: it reports a changed copy through [onChanged] while a slider
/// is dragged and through [onChangeEnd] when a change is final.
///
/// Editing one level of the override hierarchy (a song, or a song in a
/// playlist): pass [inheritedValue]. An option set at this level then gets a
/// reset button that removes it, and an unset option shows the value it
/// inherits. Without it the options are the global ones.
class VisualizerStyleOptions extends StatelessWidget {
  /// Creates the options of the style [style].
  const VisualizerStyleOptions({
    super.key,
    required this.style,
    required this.allOptions,
    required this.onChanged,
    this.onChangeEnd,
    this.song,
    this.inheritedValue,
    this.resetLabel = "Use global setting",
  });

  /// Id of the style whose options are shown. Unknown ids and styles without
  /// options show nothing.
  final String style;

  /// The edited level's `visualizerStyleOptions`, for every style.
  final Map<String, Object?> allOptions;

  /// Called while a slider moves.
  final StyleOptionsChanged onChanged;

  /// Called when a change is final (a drag ended, a choice was made, a
  /// reset). Null = [onChanged].
  final StyleOptionsChanged? onChangeEnd;

  /// The song whose folder holds the images of song-image options. Null
  /// hides those options.
  final Song? song;

  /// The value option `key` inherits when this level doesn't set it, or null
  /// to use the style's default. Null itself = the global level, with no
  /// reset buttons.
  final Object? Function(String key)? inheritedValue;

  /// Tooltip of the reset button.
  final String resetLabel;

  @override
  Widget build(BuildContext context) {
    final options = builtInVisualizer(style)?.options ?? const [];
    final here = _optionsOf(style);
    final commit = onChangeEnd ?? onChanged;
    final inherited = inheritedValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final option in options)
          if (option is! SongImageStyleOption || song != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: _OptionRow(
                canReset: inherited != null && here[option.key] != null,
                resetLabel: resetLabel,
                onReset: () => commit(_with(option.key, null)),
                child: _control(
                  option,
                  here[option.key],
                  inherited?.call(option.key) ?? option.defaultValue,
                  commit,
                ),
              ),
            ),
      ],
    );
  }

  Map<String, Object?> _optionsOf(String styleId) {
    final stored = allOptions[styleId];
    return stored is Map<String, Object?> ? stored : const {};
  }

  /// A copy of [allOptions] with option [key] of [style] set to [value], or
  /// removed when [value] is null.
  Map<String, Object?> _with(String key, Object? value) {
    final options = Map<String, Object?>.of(_optionsOf(style));
    if (value == null) {
      options.remove(key);
    } else {
      options[key] = value is double ? jsonNumber(value) : value;
    }
    final next = Map<String, Object?>.of(allOptions);
    if (options.isEmpty) {
      next.remove(style);
    } else {
      next[style] = options;
    }
    return next;
  }

  Widget _control(
    VisualizerStyleOption option,
    Object? stored,
    Object? fallback,
    StyleOptionsChanged commit,
  ) {
    switch (option) {
      case RangeStyleOption():
        return _RangeControl(
          option: option,
          value: (stored is num ? stored : fallback as num).toDouble(),
          onChanged: (value) => onChanged(_with(option.key, value)),
          onChangeEnd: (value) => commit(_with(option.key, value)),
        );
      case BooleanStyleOption():
        return ToxenSelect<String>(
          label: option.name,
          options: const [
            ToxenSelectOption(value: "", label: "<Default>"),
            ToxenSelectOption(value: "true", label: "Yes"),
            ToxenSelectOption(value: "false", label: "No"),
          ],
          value: stored is bool ? "$stored" : "${fallback ?? ""}",
          onChanged: (value) =>
              commit(_with(option.key, value.isEmpty ? null : value == "true")),
        );
      case SelectStyleOption():
        return ToxenSelect<String>(
          label: option.name,
          options: [
            for (final choice in option.choices)
              ToxenSelectOption(value: choice.value, label: choice.label),
          ],
          value: stored is String ? stored : "$fallback",
          onChanged: (value) => commit(_with(option.key, value)),
        );
      case SongImageStyleOption():
        return _SongImageControl(
          label: option.name,
          song: song!,
          value: stored is String ? stored : "",
          onChanged: (value) =>
              commit(_with(option.key, value.isEmpty ? null : value)),
        );
    }
  }
}

/// A control with the reset button at its right when [canReset].
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.canReset,
    required this.resetLabel,
    required this.onReset,
    required this.child,
  });

  final bool canReset;
  final String resetLabel;
  final VoidCallback onReset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!canReset) return child;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 6,
      children: [
        Expanded(child: child),
        ToxenIconButton(
          icon: "arrow-back-up",
          tooltip: resetLabel,
          subtle: true,
          onPressed: onReset,
        ),
      ],
    );
  }
}

/// A slider for a [RangeStyleOption]. The bubble reads "Default" at the
/// option's default.
class _RangeControl extends StatelessWidget {
  const _RangeControl({
    required this.option,
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final RangeStyleOption option;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  /// Rounds [raw] to the option's step, so `-0.1 + 3 * 0.1` is `0.2` and not
  /// `0.20000000000000004`, and `-0.0` becomes `0`.
  double _snap(double raw) {
    final decimals = _decimalsOf(option.step);
    return double.parse(raw.toStringAsFixed(decimals)) + 0.0;
  }

  static int _decimalsOf(double step) {
    final text = "$step";
    final dot = text.indexOf(".");
    if (dot < 0 || text.endsWith(".0")) return 0;
    return text.length - dot - 1;
  }

  String _label(double value) {
    if (value == option.defaultValue) return "Default";
    return "${_snap(value)}".replaceFirst(RegExp(r"\.0$"), "");
  }

  @override
  Widget build(BuildContext context) {
    final divisions = ((option.max - option.min) / option.step).round();
    return ToxenSlider(
      title: option.name,
      value: value,
      min: option.min,
      max: option.max,
      divisions: divisions,
      label: _label,
      onChanged: (raw) => onChanged(_snap(raw)),
      onChangeEnd: (raw) => onChangeEnd(_snap(raw)),
    );
  }
}

/// A select over the image files in the song's folder.
class _SongImageControl extends StatelessWidget {
  const _SongImageControl({
    required this.label,
    required this.song,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final Song song;
  final String value;
  final ValueChanged<String> onChanged;

  Future<List<String>> _images() async {
    final entries = await song.storage?.list(song) ?? const [];
    return [
      for (final entry in entries)
        if (imageExtensions.contains(extensionOf(entry.relPath))) entry.relPath,
    ]..sort();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      key: ValueKey(song.uid),
      future: _images(),
      builder: (context, snapshot) {
        final images = snapshot.data ?? const <String>[];
        return ToxenSelect<String>(
          label: label,
          hint: snapshot.hasData ? null : "Loading…",
          options: [
            const ToxenSelectOption(value: "", label: "<None>"),
            for (final image in images)
              ToxenSelectOption(value: image, label: image),
            if (value.isNotEmpty && !images.contains(value))
              ToxenSelectOption(value: value, label: value),
          ],
          value: snapshot.hasData ? value : null,
          onChanged: onChanged,
        );
      },
    );
  }
}
