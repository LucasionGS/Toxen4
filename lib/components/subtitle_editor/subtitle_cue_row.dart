import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_draft.dart";
import "subtitle_editor_controller.dart";
import "subtitle_style_form.dart";
import "subtitle_timestamp_input.dart";

/// One cue of the cue list: start and end times, the text and its style
/// options (Toxen3 `SubtitleCueRow.tsx`; `SUB-11`).
class SubtitleCueRow extends StatefulWidget {
  /// Creates the row for [cue].
  const SubtitleCueRow({
    super.key,
    required this.controller,
    required this.cue,
    required this.isActive,
    required this.isSelected,
    required this.isOverlapping,
  });

  /// The editor.
  final SubtitleEditorController controller;

  /// The cue shown.
  final DraftCue cue;

  /// Whether it is the cue playing now.
  final bool isActive;

  /// Whether it is selected.
  final bool isSelected;

  /// Whether it overlaps another cue.
  final bool isOverlapping;

  @override
  State<SubtitleCueRow> createState() => _SubtitleCueRowState();
}

class _SubtitleCueRowState extends State<SubtitleCueRow> {
  late final TextEditingController _text = TextEditingController(
    text: widget.cue.text,
  );
  final _textFocus = FocusNode();
  late bool _showStyle = !widget.cue.style.isEmpty;

  SubtitleEditorController get _editor => widget.controller;
  int get _uid => widget.cue.uid;

  @override
  void initState() {
    super.initState();
    _textFocus.addListener(_onTextFocusChanged);
  }

  @override
  void didUpdateWidget(SubtitleCueRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_text.text != widget.cue.text && !_textFocus.hasFocus) {
      _text.text = widget.cue.text;
    }
  }

  @override
  void dispose() {
    _textFocus.removeListener(_onTextFocusChanged);
    _textFocus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onTextFocusChanged() {
    if (_textFocus.hasFocus) {
      _editor.selectCue(_uid);
    } else {
      _editor.snapshot();
    }
  }

  void _onTap() {
    final keys = HardwareKeyboard.instance;
    _editor.selectCue(
      _uid,
      additive: keys.isControlPressed || keys.isMetaPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final cue = widget.cue;
    final hasStyle = !cue.style.isEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _onTap,
      child: Container(
        padding: const EdgeInsets.all(ToxenMetrics.space8),
        decoration: BoxDecoration(
          color: widget.isActive ? colors.surfaceBgActive : colors.surfaceBg,
          borderRadius: BorderRadius.circular(ToxenMetrics.radius),
          border: Border.all(
            color: widget.isSelected
                ? colors.accentColor
                : colors.borderPrimary,
          ),
        ),
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(left: widget.isActive ? 11 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Times(
                    editor: _editor,
                    cue: cue,
                    isOverlapping: widget.isOverlapping,
                    hasStyle: hasStyle,
                    isStyleOpen: _showStyle,
                    onToggleStyle: () =>
                        setState(() => _showStyle = !_showStyle),
                  ),
                  const SizedBox(height: ToxenMetrics.space6),
                  ToxenTextInput(
                    controller: _text,
                    focusNode: _textFocus,
                    hint: "Subtitle text",
                    minLines: 1,
                    maxLines: 6,
                    onChanged: (text) => _editor.updateCue(_uid, text: text),
                  ),
                  if (_showStyle) ...[
                    const SizedBox(height: ToxenMetrics.space8),
                    Divider(height: 1, color: colors.borderSecondary),
                    const SizedBox(height: ToxenMetrics.space8),
                    SubtitleStyleForm(
                      compact: true,
                      style: cue.style,
                      onChanged: (field, value) =>
                          _editor.setCueStyle(_uid, field, value),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.isActive)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: ColoredBox(color: colors.accentColor),
              ),
          ],
        ),
      ),
    );
  }
}

/// The first line of a row: times, set-to-playhead buttons and actions.
class _Times extends StatelessWidget {
  const _Times({
    required this.editor,
    required this.cue,
    required this.isOverlapping,
    required this.hasStyle,
    required this.isStyleOpen,
    required this.onToggleStyle,
  });

  final SubtitleEditorController editor;
  final DraftCue cue;
  final bool isOverlapping;
  final bool hasStyle;
  final bool isStyleOpen;
  final VoidCallback onToggleStyle;

  static const _buttonSize = 24.0;
  static const _iconSize = 14.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Wrap(
      spacing: ToxenMetrics.space4,
      runSpacing: ToxenMetrics.space4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SubtitleTimestampInput(
          value: cue.start,
          onCommit: (time) =>
              editor.updateCue(cue.uid, start: time, commit: true),
        ),
        ToxenIconButton(
          icon: "brackets-contain-start",
          size: _buttonSize,
          iconSize: _iconSize,
          subtle: true,
          tooltip: "Set start to playhead ( [ )",
          onPressed: () => editor.setStartToPlayhead(cue.uid),
        ),
        Text("-", style: TextStyle(color: colors.textMuted)),
        SubtitleTimestampInput(
          value: cue.end,
          onCommit: (time) =>
              editor.updateCue(cue.uid, end: time, commit: true),
        ),
        ToxenIconButton(
          icon: "brackets-contain-end",
          size: _buttonSize,
          iconSize: _iconSize,
          subtle: true,
          tooltip: "Set end to playhead ( ] )",
          onPressed: () => editor.setEndToPlayhead(cue.uid),
        ),
        if (isOverlapping)
          ToxenTooltip(
            message: "Overlaps another cue. Only one cue is shown at a time.",
            child: ToxenIcon(
              "alert-triangle",
              size: 16,
              color: colors.warningColor,
            ),
          ),
        ToxenIconButton(
          icon: "player-play",
          size: _buttonSize,
          iconSize: _iconSize,
          subtle: true,
          tooltip: "Play from here",
          onPressed: () => editor.seekToCue(cue.uid),
        ),
        ToxenIconButton(
          icon: "palette",
          size: _buttonSize,
          iconSize: _iconSize,
          subtle: !isStyleOpen && !hasStyle,
          active: isStyleOpen || hasStyle,
          tooltip: "Style options",
          onPressed: onToggleStyle,
        ),
        ToxenIconButton(
          icon: "row-insert-bottom",
          size: _buttonSize,
          iconSize: _iconSize,
          subtle: true,
          tooltip: "Insert cue after",
          onPressed: () => editor.insertAfter(cue.uid),
        ),
        ToxenIconButton(
          icon: "trash",
          size: _buttonSize,
          iconSize: _iconSize,
          subtle: true,
          danger: true,
          tooltip: "Delete cue",
          onPressed: () => editor.removeCue(cue.uid),
        ),
      ],
    );
  }
}
