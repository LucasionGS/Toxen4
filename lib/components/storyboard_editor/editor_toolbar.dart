import "dart:async";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_slider.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/storyboard/yaml_dump.dart";
import "bpm_finder.dart";
import "storyboard_editor_controller.dart";

/// The editor's control card (Toxen3 `.storyboard-controls`,
/// `StoryboardEditor.tsx:411-523`; `SB-25`): Save, Stop, Goto Start, BPM,
/// BPM offset with Set to Current Time, the BPM finder, playback speed, Snap
/// to Beat and Reset Zoom.
///
/// The mobile layout adds Play/Pause, Undo and Redo, which the desktop gets
/// from the music controls and the keyboard.
class EditorToolbar extends StatelessWidget {
  /// Creates the toolbar of [controller].
  const EditorToolbar({super.key, required this.controller});

  final StoryboardEditorController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final player = controller.services.player;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 16 : 24,
            vertical: isMobile ? 16 : 20,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.04),
              ],
            ),
            border: Border.all(color: colors.accentColorDim),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 32,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ListenableBuilder(
            listenable: Listenable.merge([controller, player]),
            builder: (context, _) => Wrap(
              spacing: 16,
              runSpacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ToxenButton(
                      label: "Save",
                      icon: "device-floppy",
                      onPressed: () => unawaited(controller.save()),
                    ),
                    ToxenButton(
                      label: "Stop",
                      icon: "player-stop",
                      variant: ToxenButtonVariant.danger,
                      onPressed: controller.close,
                    ),
                    ToxenButton(
                      label: "Goto Start",
                      icon: "player-skip-back",
                      variant: ToxenButtonVariant.outline,
                      onPressed: () => unawaited(controller.gotoStart()),
                    ),
                    if (isMobile) ...[
                      ToxenButton(
                        icon: player.isPlaying ? "player-pause" : "player-play",
                        variant: ToxenButtonVariant.outline,
                        onPressed: () => unawaited(player.toggle()),
                      ),
                      ToxenButton(
                        label: "Undo",
                        variant: ToxenButtonVariant.light,
                        onPressed: controller.history.canUndo
                            ? controller.undo
                            : null,
                      ),
                      ToxenButton(
                        label: "Redo",
                        variant: ToxenButtonVariant.light,
                        onPressed: controller.history.canRedo
                            ? controller.redo
                            : null,
                      ),
                    ],
                  ],
                ),
                _NumberField(
                  label: "BPM",
                  value: controller.bpm,
                  min: 60,
                  max: 200,
                  onChanged: (value) => controller.bpm = value,
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    _NumberField(
                      label: "BPM Offset (ms)",
                      value: controller.bpmOffset.inMicroseconds / 1000,
                      onChanged: (value) => controller.bpmOffset = Duration(
                        microseconds: (value * 1000).round(),
                      ),
                    ),
                    ToxenButton(
                      label: "Set to Current Time",
                      variant: ToxenButtonVariant.light,
                      compact: true,
                      onPressed: () =>
                          controller.bpmOffset = controller.songTime,
                    ),
                  ],
                ),
                BpmFinder(controller: controller),
                SizedBox(
                  width: 300,
                  child: _SpeedSlider(controller: controller),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    ToxenButton(
                      label: "Snap to Beat",
                      icon: "align-center",
                      variant: ToxenButtonVariant.outline,
                      onPressed: () => unawaited(controller.snapToBeat()),
                    ),
                    ToxenButton(
                      label: "Reset Zoom",
                      variant: ToxenButtonVariant.light,
                      compact: true,
                      onPressed: () => controller.zoom = 1,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Playback speed 0.5x to 2x in steps of 0.1, with the marks under it.
class _SpeedSlider extends StatelessWidget {
  const _SpeedSlider({required this.controller});

  final StoryboardEditorController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final marks = TextStyle(fontSize: 11, color: colors.textMuted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToxenSlider(
          title: "Playback Speed",
          value: controller.speed.clamp(0.5, 2.0),
          min: 0.5,
          max: 2,
          divisions: 15,
          label: ToxenSliderLabels.multiplier,
          onChanged: (value) =>
              controller.speed = (value * 10).roundToDouble() / 10,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("0.5x", style: marks),
              Text("1x", style: marks),
              Text("1.5x", style: marks),
              Text("2x", style: marks),
            ],
          ),
        ),
      ],
    );
  }
}

/// A labelled number field that shows [value] while it isn't being edited
/// and reports parsed numbers, kept within [min] and [max] (Mantine
/// `NumberInput`).
class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double? min;
  final double? max;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final _text = TextEditingController(text: _show(widget.value));
  final _focus = FocusNode();

  static String _show(double value) => dumpYamlNumber(value);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(_NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != oldWidget.value) {
      _text.text = _show(widget.value);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Clamps on blur, so typing "128" doesn't jump through 60 at "1".
  void _onFocus() {
    if (_focus.hasFocus) return;
    final value = double.tryParse(_text.text);
    if (value != null) {
      final clamped = value.clamp(
        widget.min ?? double.negativeInfinity,
        widget.max ?? double.infinity,
      );
      if (clamped != widget.value) widget.onChanged(clamped);
      _text.text = _show(clamped);
    } else {
      _text.text = _show(widget.value);
    }
  }

  void _onChanged(String text) {
    final value = double.tryParse(text);
    if (value == null) return;
    final min = widget.min;
    final max = widget.max;
    if ((min != null && value < min) || (max != null && value > max)) return;
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return ToxenTextInput(
      label: widget.label,
      controller: _text,
      focusNode: _focus,
      width: 150,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r"^-?\d*\.?\d*")),
      ],
      onChanged: _onChanged,
      onSubmitted: (_) => _focus.unfocus(),
    );
  }
}
