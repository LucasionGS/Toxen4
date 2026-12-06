import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_icon_button.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../toxen/storyboard/storyboard_values.dart";
import "../../music_controls/time_format.dart";
import "../model/editor_commands.dart";
import "../model/editor_event.dart";
import "../storyboard_editor_session.dart";

/// Start, end and length of an event as `mm:ss.mmm` fields. Each field has
/// nudge buttons (one grid step), "Set to playhead" (the old dialog's Set)
/// and "Go" (seek there). Typing sends `SetEventTimes`, and keystrokes in
/// one field merge into one undo step. With several events selected, the
/// start field moves them all (`MoveEvents`), and end and length are hidden.
class EventTimeFields extends StatelessWidget {
  /// Creates the fields for [ids], showing [primary]'s times.
  const EventTimeFields({
    super.key,
    required this.session,
    required this.ids,
    required this.primary,
    this.isTouch = false,
  });

  final StoryboardEditorSession session;
  final Set<EventId> ids;
  final EventId primary;
  final bool isTouch;

  /// Formats [time] for a field: `01:21.000`.
  static String format(Duration time) => formatTimestamp(time, showMs: true);

  @override
  Widget build(BuildContext context) {
    final event = session.state.document.byId(primary)?.event;
    if (event == null) return const SizedBox.shrink();
    final state = session.state;
    final host = session.host;
    final step = Duration(microseconds: (state.grid.stepMs * 1000).round());
    final isMulti = ids.length > 1;

    void setTimes({Duration? start, Duration? end}) =>
        state.execute(SetEventTimes(primary, start: start, end: end));

    // Several events move together by how far the primary's start moved
    void moveStart(Duration start) =>
        state.execute(MoveEvents(ids, start - event.start, isNudge: true));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _TimeField(
          label: isMulti ? "Start (moves all)" : "Start",
          value: event.start,
          isTouch: isTouch,
          onChanged: isMulti ? moveStart : (time) => setTimes(start: time),
          step: step,
          onSetToPlayhead: () {
            final time = host.position;
            if (isMulti) {
              moveStart(time);
            } else {
              setTimes(start: time);
            }
          },
          onGo: () => unawaited(session.seek(event.start)),
        ),
        if (!isMulti) ...[
          _TimeField(
            label: "End",
            value: event.end,
            isTouch: isTouch,
            onChanged: (time) => setTimes(end: time),
            step: step,
            onSetToPlayhead: () => setTimes(end: host.position),
            onGo: () => unawaited(session.seek(event.end)),
          ),
          _TimeField(
            label: "Length",
            value: event.end - event.start,
            isTouch: isTouch,
            minimum: minEventLength,
            onChanged: (length) => setTimes(end: event.start + length),
            step: step,
          ),
        ],
      ],
    );
  }
}

/// One time field: the text, nudge buttons, and optionally Set and Go.
class _TimeField extends StatefulWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.step,
    required this.isTouch,
    this.minimum = Duration.zero,
    this.onSetToPlayhead,
    this.onGo,
  });

  final String label;
  final Duration value;

  /// The smallest time the field accepts.
  final Duration minimum;
  final ValueChanged<Duration> onChanged;

  /// How far the nudge buttons move the value.
  final Duration step;
  final bool isTouch;
  final VoidCallback? onSetToPlayhead;
  final VoidCallback? onGo;

  @override
  State<_TimeField> createState() => _TimeFieldState();
}

class _TimeFieldState extends State<_TimeField> {
  late final _controller = TextEditingController(
    text: EventTimeFields.format(widget.value),
  );
  bool _isValid = true;

  @override
  void didUpdateWidget(_TimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep what is typed while it already means the value, so a partly
    // typed "1:2" isn't rewritten under the cursor
    if (oldWidget.value == widget.value) return;
    final typed = parseStoryboardTime(_controller.text);
    if (typed != widget.value) {
      _controller.text = EventTimeFields.format(widget.value);
      _isValid = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onText(String text) {
    final time = parseStoryboardTime(text);
    final isValid = time != null && time >= widget.minimum;
    if (isValid != _isValid) setState(() => _isValid = isValid);
    if (isValid) widget.onChanged(time);
  }

  void _nudge(int direction) {
    final next = widget.value + widget.step * direction;
    widget.onChanged(next < widget.minimum ? widget.minimum : next);
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.isTouch ? 48.0 : 32.0;
    final actions = [
      ToxenIconButton(
        icon: "minus",
        tooltip: "Earlier by a grid step",
        size: size,
        onPressed: () => _nudge(-1),
      ),
      ToxenIconButton(
        icon: "plus",
        tooltip: "Later by a grid step",
        size: size,
        onPressed: () => _nudge(1),
      ),
      if (widget.onSetToPlayhead != null)
        ToxenIconButton(
          icon: "current-location",
          tooltip: "Set to playhead",
          size: size,
          onPressed: widget.onSetToPlayhead,
        ),
      if (widget.onGo != null)
        ToxenIconButton(
          icon: "arrow-right",
          tooltip: "Go to this time",
          size: size,
          onPressed: widget.onGo,
        ),
    ];
    final input = ToxenTextInput(
      controller: _controller,
      label: widget.label,
      error: _isValid ? null : "Invalid time",
      onChanged: _onText,
    );
    if (widget.isTouch) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          input,
          Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 2,
      children: [
        Expanded(child: input),
        // The label sits above the input, and the buttons line up with it
        for (final action in actions) action,
      ],
    );
  }
}
