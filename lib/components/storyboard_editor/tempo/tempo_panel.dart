import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_segmented.dart";
import "../../../theme/kit/toxen_surfaces.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_metrics.dart";
import "../../../toxen/storyboard/storyboard_values.dart";
import "../model/beat_grid.dart";
import "../model/editor_commands.dart";
import "../storyboard_editor_session.dart";
import "tap_box.dart";

/// The BPM and grid controls. They are the content of the desktop
/// `TempoButton` popover, of the mobile `showTempoSheet`, and of the
/// inspector's `StoryboardSettingsPanel`:
///
/// - a BPM field (`SetTempo`);
/// - the beat offset field, with "Set to playhead";
/// - "Detect tempo", which analyses the song (only where it can);
/// - the `TapBox` (tap tempo, Apply BPM, Apply offset);
/// - the grid division (`ToxenSegmented` of `GridDivision`) and a snap
///   toggle (`EditorState.division` and `isSnapping`).
class TempoPanel extends StatelessWidget {
  /// Creates the panel.
  const TempoPanel({super.key, required this.session, this.isTouch = false});

  final StoryboardEditorSession session;
  final bool isTouch;

  /// Formats a tempo for its field: whole numbers plain, others with up to
  /// two decimals.
  static String formatBpm(double bpm) {
    if (bpm == bpm.roundToDouble()) return "${bpm.round()}";
    return bpm
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r"0+$"), "")
        .replaceFirst(RegExp(r"\.$"), "");
  }

  /// Formats a beat offset for its field, in seconds.
  static String formatOffset(Duration offset) =>
      (offset.inMicroseconds / 1e6).toStringAsFixed(3);

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final document = state.document;
        final offsetButton = ToxenButton(
          label: "Set to playhead",
          variant: ToxenButtonVariant.light,
          compact: !isTouch,
          onPressed: () =>
              state.execute(SetTempo(bpmOffset: session.host.position)),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            _TempoField(
              key: const ValueKey("bpm-field"),
              label: "BPM",
              text: formatBpm(document.bpm),
              parse: (text) {
                final bpm = double.tryParse(text.trim());
                return bpm != null && bpm.isFinite && bpm > 0 ? bpm : null;
              },
              error: "BPM must be above 0",
              onChanged: (bpm) => state.execute(SetTempo(bpm: bpm)),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _TempoField(
                  key: const ValueKey("offset-field"),
                  label: "Beat offset (seconds)",
                  text: formatOffset(document.bpmOffset),
                  allowNegative: true,
                  parse: (text) =>
                      parseStoryboardTime(text)?.inMicroseconds.toDouble(),
                  error: "Invalid offset",
                  onChanged: (micros) => state.execute(
                    SetTempo(bpmOffset: Duration(microseconds: micros.round())),
                  ),
                ),
                Align(alignment: Alignment.centerLeft, child: offsetButton),
              ],
            ),
            if (session.canAnalyze)
              _DetectTempo(session: session, isTouch: isTouch),
            TapBox(session: session, isTouch: isTouch),
            _GridControls(session: session, isTouch: isTouch),
          ],
        );
      },
    );
  }
}

/// The "Detect tempo" button: analyses the song and sets the BPM and the
/// beat offset (`StoryboardEditorSession.detectTempo`), with a busy state.
class _DetectTempo extends StatelessWidget {
  const _DetectTempo({required this.session, required this.isTouch});

  final StoryboardEditorSession session;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final isBusy = session.isDetectingTempo;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            ToxenButton(
              key: const ValueKey("detect-tempo"),
              label: isBusy ? "Detecting tempo..." : "Detect tempo",
              icon: "wand",
              variant: ToxenButtonVariant.light,
              compact: !isTouch,
              expand: true,
              onPressed: isBusy ? null : () => unawaited(session.detectTempo()),
            ),
            if (isBusy)
              LinearProgressIndicator(
                color: context.toxenColors.accentColor,
                backgroundColor: context.toxenColors.accentColorDim,
              ),
          ],
        );
      },
    );
  }
}

/// A numeric field that shows a tempo value and reports valid edits.
class _TempoField extends StatefulWidget {
  const _TempoField({
    super.key,
    required this.label,
    required this.text,
    required this.parse,
    required this.error,
    required this.onChanged,
    this.allowNegative = false,
  });

  final String label;

  /// The current value as the field shows it.
  final String text;

  /// The value [text] means, or null when it isn't valid.
  final double? Function(String text) parse;
  final String error;
  final ValueChanged<double> onChanged;
  final bool allowNegative;

  @override
  State<_TempoField> createState() => _TempoFieldState();
}

class _TempoFieldState extends State<_TempoField> {
  late final _controller = TextEditingController(text: widget.text);
  bool _isValid = true;

  @override
  void didUpdateWidget(_TempoField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text) return;
    // The document changed (undo, Apply BPM). Typing that already means the
    // new value stays as typed
    if (widget.parse(_controller.text) != widget.parse(widget.text)) {
      _controller.text = widget.text;
      _isValid = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onText(String text) {
    final value = widget.parse(text);
    if ((value != null) != _isValid) setState(() => _isValid = value != null);
    if (value != null) widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return ToxenTextInput(
      controller: _controller,
      label: widget.label,
      error: _isValid ? null : widget.error,
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: widget.allowNegative,
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(widget.allowNegative ? r"^-?[\d:.]*" : r"^\d*\.?\d*"),
        ),
      ],
      onChanged: _onText,
    );
  }
}

/// The division selector and the snap toggle.
class _GridControls extends StatelessWidget {
  const _GridControls({required this.session, required this.isTouch});

  final StoryboardEditorSession session;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final state = session.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          "Grid division",
          style: TextStyle(
            color: colors.accentColor,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        ToxenSegmented<GridDivision>(
          expand: true,
          minSegmentHeight: isTouch ? 48 : 32,
          value: state.division,
          segments: [
            for (final division in GridDivision.values)
              ToxenSegment(value: division, label: division.label),
          ],
          onChanged: (division) => state.division = division,
        ),
        ToxenCheckbox(
          label: "Snap to grid",
          help: "Hold Shift while dragging to skip snapping.",
          value: state.isSnapping,
          onChanged: (value) => state.isSnapping = value,
        ),
      ],
    );
  }
}

/// Shows [TempoPanel] in a bottom sheet. On mobile, the app bar's ⋮ "BPM &
/// grid" item opens it.
Future<void> showTempoSheet(
  BuildContext context,
  StoryboardEditorSession session,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: const Color(0x00000000),
    barrierColor: const Color(0xB3000000),
    builder: (context) {
      final colors = context.toxenColors;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: ToxenSurfaces.dropdownFill,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(ToxenMetrics.radiusMobileSheet),
          ),
          border: Border(top: BorderSide(color: colors.accentColorDim)),
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Text(
                "BPM & grid",
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TempoPanel(session: session, isTouch: true),
            ],
          ),
        ),
      );
    },
  );
}
