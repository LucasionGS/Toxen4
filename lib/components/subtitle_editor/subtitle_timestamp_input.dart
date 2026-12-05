import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_surfaces.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_timestamp.dart";

/// A time field showing `mm:ss.mmm` that commits when it loses focus or on
/// Enter (Toxen3 `SubtitleTimestampInput.tsx`). Text that isn't a time is
/// replaced by the current value again.
class SubtitleTimestampInput extends StatefulWidget {
  /// Creates the field for [value]; [onCommit] gets the typed time.
  const SubtitleTimestampInput({
    super.key,
    required this.value,
    required this.onCommit,
  });

  /// The time shown while the field isn't being edited.
  final Duration value;

  /// Called with the time the user typed.
  final ValueChanged<Duration> onCommit;

  /// Width of the field.
  static const width = 92.0;

  @override
  State<SubtitleTimestampInput> createState() => _SubtitleTimestampInputState();
}

class _SubtitleTimestampInputState extends State<SubtitleTimestampInput> {
  late final TextEditingController _text = TextEditingController(
    text: formatEditorTimestamp(widget.value),
  );
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(SubtitleTimestampInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus) _showValue();
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _showValue() {
    final shown = formatEditorTimestamp(widget.value);
    if (_text.text != shown) _text.text = shown;
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) _commit();
  }

  void _commit() {
    final time = parseEditorTimestamp(_text.text);
    if (time == null) return _showValue();
    if (time != widget.value) widget.onCommit(time);
    _showValue();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return SizedBox(
      width: SubtitleTimestampInput.width,
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, _) => DecoratedBox(
          decoration: ToxenSurfaces.field(colors, focused: _focus.hasFocus),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ToxenMetrics.space8,
              vertical: ToxenMetrics.space6,
            ),
            child: EditableText(
              controller: _text,
              focusNode: _focus,
              style: TextStyle(
                color: colors.textPrimary,
                fontFamily: "monospace",
                fontSize: 12,
              ),
              cursorColor: colors.accentColor,
              backgroundCursorColor: colors.textMuted,
              selectionColor: colors.accentColorActive,
              keyboardType: TextInputType.datetime,
              onSubmitted: (_) => _focus.unfocus(),
            ),
          ),
        ),
      ),
    );
  }
}
