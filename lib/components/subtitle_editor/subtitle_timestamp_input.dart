import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_surfaces.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_timestamp.dart";
import "subtitle_editor_metrics.dart";

/// A time field showing `mm:ss.mmm` that commits when it loses focus or on
/// Enter (Toxen3 `SubtitleTimestampInput.tsx`). Text that isn't a time is
/// replaced by the current value again. On touch layouts the field is taller
/// with larger text, brings up the number keyboard and selects its text when
/// tapped.
class SubtitleTimestampInput extends StatefulWidget {
  /// Creates the field for [value]; [onCommit] gets the typed time.
  const SubtitleTimestampInput({
    super.key,
    required this.value,
    required this.onCommit,
    this.width = defaultWidth,
  });

  /// The time shown while the field isn't being edited.
  final Duration value;

  /// Called with the time the user typed.
  final ValueChanged<Duration> onCommit;

  /// Width of the field on desktop.
  static const defaultWidth = 92.0;

  /// Width of the field; null = as wide as the parent allows, for a field
  /// in an `Expanded`.
  final double? width;

  /// Width of the field on touch layouts when it is not stretched.
  static const touchWidth = 116.0;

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
    if (!_focus.hasFocus) return _commit();
    // The whole time is replaced far more often than edited, and a thumb
    // can't place the caret precisely
    if (ToxenLayoutScope.isMobileOf(context)) {
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    }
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
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    return SizedBox(
      width: widget.width,
      height: isMobile ? SubtitleEditorMetrics.touchButtonSize : null,
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, _) => DecoratedBox(
          decoration: ToxenSurfaces.field(colors, focused: _focus.hasFocus),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? ToxenMetrics.space10 : ToxenMetrics.space8,
              vertical: ToxenMetrics.space6,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: EditableText(
                controller: _text,
                focusNode: _focus,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontFamily: "monospace",
                  fontSize: isMobile ? 15 : 12,
                ),
                cursorColor: colors.accentColor,
                backgroundCursorColor: colors.textMuted,
                selectionColor: colors.accentColorActive,
                keyboardType: TextInputType.datetime,
                inputFormatters: [
                  // An SRT time ("00:01:02,500") pastes with a comma
                  TextInputFormatter.withFunction(
                    (old, value) =>
                        value.copyWith(text: value.text.replaceAll(",", ".")),
                  ),
                  FilteringTextInputFormatter.allow(RegExp(r"[0-9:.\s]")),
                ],
                onSubmitted: (_) => _focus.unfocus(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
