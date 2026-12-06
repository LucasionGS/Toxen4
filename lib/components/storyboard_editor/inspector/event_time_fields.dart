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
/// and "Go" (seek there). With several events selected, the start field
/// moves them all (`MoveEvents`), and end and length are hidden.
///
/// Typing applies each time the command would take as it is
/// (`SetEventTimes`, merged into one undo step per field). A time the
/// command would clamp (an end before the start, a start past the end, a
/// move before 0) is shown as invalid and changes nothing, so a half-typed
/// time never moves the event or rewrites the field. Leaving the field or
/// pressing Enter puts the event's time back in the field, formatted, and
/// a time left invalid puts back the time from before the typing.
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

    // `MoveEvents` keeps the earliest event at 0 or later
    var earliest = event.start;
    for (final other in state.document.byIds(ids)) {
      if (other.event.start < earliest) earliest = other.event.start;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _TimeField(
          label: isMulti ? "Start (moves all)" : "Start",
          value: event.start,
          isTouch: isTouch,
          accepts: isMulti
              ? (time) => earliest + (time - event.start) >= Duration.zero
              : (time) =>
                    time >= Duration.zero && time <= event.end - minEventLength,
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
            accepts: (time) => time >= event.start + minEventLength,
            onChanged: (time) => setTimes(end: time),
            step: step,
            onSetToPlayhead: () => setTimes(end: host.position),
            onGo: () => unawaited(session.seek(event.end)),
          ),
          _TimeField(
            label: "Length",
            value: event.end - event.start,
            isTouch: isTouch,
            accepts: (length) => length >= minEventLength,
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
    required this.accepts,
    required this.onChanged,
    required this.step,
    required this.isTouch,
    this.onSetToPlayhead,
    this.onGo,
  });

  final String label;
  final Duration value;

  /// Whether [onChanged] would take a typed time as it is. Typed times it
  /// refuses are shown as invalid and not applied.
  final bool Function(Duration time) accepts;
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
  final _focus = FocusNode(debugLabel: "EventTimeField");
  bool _isValid = true;

  // The value before the first typed time was applied, put back when the
  // field is left with a time that isn't valid. Null while nothing typed
  // was applied.
  Duration? _typedFrom;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(_TimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;
    // While the field has the focus, the text stays as typed when it already
    // means the value. Typing never changes the value to anything else,
    // since times the command would clamp aren't applied, so only a nudge,
    // Set to playhead or an undo rewrites the text under the cursor.
    if (_focus.hasFocus &&
        parseStoryboardTime(_controller.text) == widget.value) {
      return;
    }
    _typedFrom = null;
    _showValue();
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _showValue() {
    final text = EventTimeFields.format(widget.value);
    if (_controller.text != text) _controller.text = text;
    if (!_isValid) setState(() => _isValid = true);
  }

  void _onFocus() {
    if (!_focus.hasFocus) _commit();
  }

  /// Leaving the field or pressing Enter: a valid time stays and is
  /// formatted. An invalid one is dropped, and the value from before the
  /// typing is put back, since its valid prefixes ("0", "02") were applied
  /// on the way.
  void _commit() {
    final from = _typedFrom;
    _typedFrom = null;
    if (!_isValid && from != null && from != widget.value) {
      widget.onChanged(from);
    }
    _showValue();
  }

  void _onText(String text) {
    final time = parseStoryboardTime(text);
    final isValid = time != null && widget.accepts(time);
    if (isValid != _isValid) setState(() => _isValid = isValid);
    if (isValid && time != widget.value) {
      _typedFrom ??= widget.value;
      widget.onChanged(time);
    }
  }

  // A nudge past a limit stops at it: the command clamps, and the field
  // shows where the event ended up
  void _nudge(int direction) =>
      widget.onChanged(widget.value + widget.step * direction);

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
      focusNode: _focus,
      label: widget.label,
      error: _isValid ? null : "Invalid time",
      onChanged: _onText,
      onSubmitted: (_) => _commit(),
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
