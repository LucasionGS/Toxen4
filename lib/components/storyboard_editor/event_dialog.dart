import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_color_input.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/storyboard/storyboard.dart";
import "../../toxen/storyboard/storyboard_component.dart";
import "../../toxen/storyboard/storyboard_components.dart";
import "../../toxen/storyboard/storyboard_values.dart";
import "../../visualizers/visualizer_registry.dart";
import "../edit_song/background_file_selector.dart";
import "../edit_song/background_file_source.dart";
import "../music_controls/time_format.dart";
import "storyboard_editor_controller.dart";

/// Opens the New Event / Edit Event dialog on the event at [index] of
/// [controller]'s events (Toxen3 `EditEvent`; `SB-28`): start and end with
/// Go and Set, the component, a field per argument, Duplicate and Delete.
///
/// Changes apply as they are made, so the background previews them; the
/// events are sorted and an undo step is taken when the dialog closes.
Future<void> showEventDialog(
  BuildContext context,
  StoryboardEditorController controller,
  int index, {
  required bool isNew,
}) async {
  await showToxenModal<void>(
    context,
    title: isNew ? "New Event" : "Edit Event",
    size: ToxenModalSize.lg,
    builder: (context) => _EventForm(controller: controller, index: index),
  );
  controller.commitDialog();
}

class _EventForm extends StatefulWidget {
  const _EventForm({required this.controller, required this.index});

  final StoryboardEditorController controller;
  final int index;

  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<_EventForm> {
  late StoryboardEvent _event = widget.controller.events[widget.index];
  late final _start = TextEditingController(text: _format(_event.start));
  late final _end = TextEditingController(text: _format(_event.end));
  bool _isStartValid = true;
  bool _isEndValid = true;

  StoryboardEditorController get _controller => widget.controller;

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  /// `hh?:mm:ss`, with `.ms` when the time has a fraction (Toxen3
  /// `Time.FORMATS`).
  static String _format(Duration time) => formatTimestamp(
    time,
    showMs: time.inMicroseconds % Duration.microsecondsPerSecond != 0,
  );

  void _update(StoryboardEvent event) {
    setState(() => _event = event);
    _controller.updateEvent(widget.index, event);
  }

  void _setArgument(String identifier, Object? value) {
    final data = Map<String, Object?>.of(_event.data);
    if (value == null) {
      data.remove(identifier);
    } else {
      data[identifier] = value;
    }
    _update(_event.copyWith(data: data));
  }

  void _onTimeChanged(String text, {required bool isStart}) {
    final time = parseStoryboardTime(text);
    setState(() {
      if (isStart) {
        _isStartValid = time != null;
      } else {
        _isEndValid = time != null;
      }
    });
    if (time == null) return;
    _update(
      isStart ? _event.copyWith(start: time) : _event.copyWith(end: time),
    );
  }

  void _setToCurrent({required bool isStart}) {
    final time = _controller.songTime;
    final text = formatTimestamp(time, showMs: true);
    if (isStart) {
      _start.text = text;
      _isStartValid = true;
      _update(_event.copyWith(start: time));
    } else {
      _end.text = text;
      _isEndValid = true;
      _update(_event.copyWith(end: time));
    }
  }

  @override
  Widget build(BuildContext context) {
    final component = storyboardComponentsById[_event.component];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _TimeRow(
          label: "Start time",
          controller: _start,
          isValid: _isStartValid,
          setLabel: "Set Start",
          onChanged: (text) => _onTimeChanged(text, isStart: true),
          onGo: () => unawaited(_controller.services.player.seek(_event.start)),
          onSet: () => _setToCurrent(isStart: true),
        ),
        _TimeRow(
          label: "End time",
          controller: _end,
          isValid: _isEndValid,
          setLabel: "Set End",
          onChanged: (text) => _onTimeChanged(text, isStart: false),
          onGo: () => unawaited(_controller.services.player.seek(_event.end)),
          onSet: () => _setToCurrent(isStart: false),
        ),
        ToxenSelect<String>(
          label: "Component",
          value: _event.component,
          options: [
            if (component == null)
              ToxenSelectOption(
                value: _event.component,
                label: _event.component,
              ),
            for (final option in storyboardComponents)
              ToxenSelectOption(value: option.id, label: option.name),
          ],
          onChanged: (id) => _update(_event.copyWith(component: id)),
        ),
        Text(
          "Properties",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: context.toxenColors.textPrimary,
          ),
        ),
        if (component == null)
          const Text("Select component to see properties")
        else
          for (final argument in component.arguments)
            _ArgumentField(
              key: ValueKey("${_event.component}.${argument.identifier}"),
              argument: argument,
              value: _event.data[argument.identifier],
              controller: _controller,
              onChanged: (value) => _setArgument(argument.identifier, value),
            ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ToxenButton(
              label: "+ Duplicate",
              variant: ToxenButtonVariant.filled,
              onPressed: () {
                _controller.duplicateEvent(widget.index);
                Navigator.of(context).pop();
              },
            ),
            ToxenButton(
              label: "Delete",
              variant: ToxenButtonVariant.danger,
              onPressed: () {
                _controller.deleteEvent(widget.index);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// A time field with Go and Set buttons and the "Invalid time" note.
class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.label,
    required this.controller,
    required this.isValid,
    required this.setLabel,
    required this.onChanged,
    required this.onGo,
    required this.onSet,
  });

  final String label;
  final TextEditingController controller;
  final bool isValid;
  final String setLabel;
  final ValueChanged<String> onChanged;
  final VoidCallback onGo;
  final VoidCallback onSet;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 8,
      children: [
        Expanded(
          child: ToxenTextInput(
            label: label,
            controller: controller,
            error: isValid ? null : "Invalid time",
            onChanged: onChanged,
          ),
        ),
        ToxenButton(label: "Go", compact: true, onPressed: onGo),
        ToxenButton(
          label: setLabel,
          variant: ToxenButtonVariant.light,
          compact: true,
          onPressed: onSet,
        ),
      ],
    );
  }
}

/// The input for one component argument, by its type (Toxen3
/// `ComponentButton`).
class _ArgumentField extends StatelessWidget {
  const _ArgumentField({
    super.key,
    required this.argument,
    required this.value,
    required this.controller,
    required this.onChanged,
  });

  final ComponentArgument argument;
  final Object? value;
  final StoryboardEditorController controller;

  /// Called with the new value, or null to remove the argument.
  final ValueChanged<Object?> onChanged;

  String get _label => "${argument.name}${argument.required ? " *" : ""}";

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final description = argument.description;
    switch (argument.type) {
      case ComponentArgumentType.string:
        return ToxenTextInput(
          label: _label,
          description: description,
          hint: argument.placeholder,
          initialValue: value == null ? "" : "$value",
          onChanged: onChanged,
        );
      case ComponentArgumentType.number:
        return ToxenTextInput(
          label: _label,
          description: description,
          hint: argument.placeholder,
          // NumberInput with `decimalScale={2} fixedDecimalScale`
          initialValue: value is num ? value.toStringAsFixed(2) : "",
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r"^-?\d*\.?\d{0,2}")),
          ],
          onChanged: (text) {
            final number = double.tryParse(text);
            if (text.trim().isEmpty) {
              onChanged(null);
            } else if (number != null) {
              onChanged(
                number == number.roundToDouble() ? number.round() : number,
              );
            }
          },
        );
      case ComponentArgumentType.boolean:
        return ToxenCheckbox(
          label: _label,
          help: description,
          value: value == true,
          onChanged: (checked) => onChanged(checked),
        );
      case ComponentArgumentType.color:
        final color =
            (value is String
                ? StoryboardColor.tryParseHex(value)
                : StoryboardColor.tryFromList(value)) ??
            StoryboardColor.white;
        return ToxenColorInput(
          label: _label,
          description: description,
          value: Color.fromARGB(
            255,
            color.red.round().clamp(0, 255),
            color.green.round().clamp(0, 255),
            color.blue.round().clamp(0, 255),
          ),
          // Toxen3 `hexToRgbArray`: alpha 255 from a six-digit colour
          onChanged: (picked) => onChanged([
            (picked.r * 255).round(),
            (picked.g * 255).round(),
            (picked.b * 255).round(),
            255,
          ]),
        );
      case ComponentArgumentType.visualizerStyle:
        final current = value is String ? value : null;
        return ToxenSelect<String?>(
          label: _label,
          description: description,
          value: current,
          options: [
            if (current != null && builtInVisualizer(current) == null)
              ToxenSelectOption(value: current, label: current),
            for (final style in builtInVisualizers)
              ToxenSelectOption(value: style.id, label: style.name),
          ],
          onChanged: onChanged,
        );
      case ComponentArgumentType.select:
        final current = value is String ? value : null;
        return ToxenSelect<String?>(
          label: _label,
          description: description,
          value: current,
          options: [
            if (current != null && !argument.selectData.contains(current))
              ToxenSelectOption(value: current, label: current),
            for (final option in argument.selectData)
              ToxenSelectOption(value: option, label: option),
          ],
          onChanged: onChanged,
        );
      case ComponentArgumentType.selectImage:
        return BackgroundFileSelector(
          source: SongImageSource(controller.song),
          value: value is String ? value : null,
          label: _label,
          description: description,
          onChanged: onChanged,
        );
    }
  }
}
