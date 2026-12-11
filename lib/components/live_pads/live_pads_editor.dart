import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_color_input.dart";
import "../../theme/kit/toxen_field.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_segmented.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/storyboard/live/live_pad.dart";
import "../../toxen/storyboard/live/live_pad_effects.dart";
import "../../toxen/storyboard/live/live_pad_layout.dart";
import "live_pad_button.dart";
import "live_pads_controller.dart";

/// Opens the "Edit pads" dialog: pick a pad on the grid, then change its
/// label, key, effect, mode and colour, or reset every pad. Saves into the
/// `livePads` setting through [controller]; the pad keys don't fire while it
/// is open.
Future<void> showLivePadsEditor(
  BuildContext context,
  LivePadsController controller,
) async {
  final draft = ValueNotifier(controller.layout);
  final selected = ValueNotifier(0);
  controller.isEditing = true;
  try {
    final result = await showToxenModal<LivePadLayout>(
      context,
      title: "Edit pads",
      size: ToxenModalSize.lg,
      builder: (context) => LivePadsEditor(draft: draft, selected: selected),
      footerBuilder: (context) => _Footer(draft: draft),
    );
    if (result != null) controller.setLayout(result);
  } finally {
    controller.isEditing = false;
    draft.dispose();
    selected.dispose();
  }
}

/// The body of the "Edit pads" dialog: the pad grid to pick from and the
/// picked pad's fields. Edits go into [draft]; the dialog's Save stores it.
class LivePadsEditor extends StatelessWidget {
  /// Creates the editor over [draft], with the pad at index [selected]
  /// picked.
  const LivePadsEditor({
    super.key,
    required this.draft,
    required this.selected,
  });

  /// The layout being edited.
  final ValueNotifier<LivePadLayout> draft;

  /// Index of the picked pad in [draft]'s pads.
  final ValueNotifier<int> selected;

  static const _gap = 8.0;
  static const _padHeight = 50.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([draft, selected]),
      builder: (context, _) {
        final pads = draft.value.pads;
        final index = selected.value.clamp(0, pads.length - 1);
        const columns = LivePadLayout.columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var row = 0; row * columns < pads.length; row++)
              Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: Row(
                  children: [
                    for (var i = row * columns; i < (row + 1) * columns; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: i % columns == 0 ? 0 : _gap,
                          ),
                          child: i < pads.length
                              ? LivePadButton(
                                  pad: pads[i],
                                  isLit: false,
                                  isSelected: i == index,
                                  height: _padHeight,
                                  onTap: () => selected.value = i,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: _gap),
            _PadFields(
              pad: pads[index],
              onChanged: (pad) => draft.value = draft.value.replace(pad),
            ),
          ],
        );
      },
    );
  }
}

/// The picked pad's label, key, effect, mode and colour.
class _PadFields extends StatelessWidget {
  const _PadFields({required this.pad, required this.onChanged});

  final LivePad pad;
  final ValueChanged<LivePad> onChanged;

  static const _customEffect = "";
  static const _keyWidth = 170.0;
  static const _gap = 12.0;

  void _pickEffect(String id) {
    final effect = LivePadEffect.byId(id);
    if (effect == null) return;
    final old = LivePadEffect.of(pad);
    final keepsLabel = pad.label.isNotEmpty && pad.label != old?.name;
    onChanged(
      effect.toPad(
        id: pad.id,
        key: pad.key,
        label: keepsLabel ? pad.label : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effect = LivePadEffect.of(pad);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ToxenTextInput(
                key: ValueKey((pad.id, effect?.id)),
                label: "Label",
                initialValue: pad.label,
                onChanged: (label) => onChanged(pad.copyWith(label: label)),
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              width: _keyWidth,
              child: ToxenField(
                label: "Key",
                child: _KeyCapture(
                  key: ValueKey(pad.id),
                  value: pad.key,
                  onChanged: (key) => onChanged(pad.copyWith(key: key)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: _gap),
        ToxenSelect<String>(
          label: "Effect",
          value: effect?.id ?? _customEffect,
          options: [
            if (effect == null)
              const ToxenSelectOption(
                value: _customEffect,
                label: "Custom",
                enabled: false,
              ),
            for (final option in livePadEffects)
              ToxenSelectOption(value: option.id, label: option.name),
          ],
          onChanged: _pickEffect,
        ),
        const SizedBox(height: _gap),
        ToxenField(
          label: "Mode",
          description: pad.mode == LivePadMode.hit
              ? "Runs for ${pad.length.inMilliseconds} ms from the press."
              : "Runs while the pad or its key is held.",
          child: ToxenSegmented<LivePadMode>(
            segments: const [
              ToxenSegment(value: LivePadMode.hit, label: "Hit"),
              ToxenSegment(value: LivePadMode.hold, label: "Hold"),
            ],
            value: pad.mode,
            onChanged: (mode) => onChanged(pad.copyWith(mode: mode)),
          ),
        ),
        const SizedBox(height: _gap),
        ToxenColorInput(
          label: "Colour",
          value: Color(pad.color),
          onChanged: (color) =>
              onChanged(pad.copyWith(color: color.toARGB32())),
        ),
      ],
    );
  }
}

/// Shows a pad's key; click it and press a key to assign that key. A key
/// another pad had moves to this one.
class _KeyCapture extends StatefulWidget {
  const _KeyCapture({super.key, required this.value, required this.onChanged});

  final String value;

  /// Called with the new key, or an empty string to clear it.
  final ValueChanged<String> onChanged;

  @override
  State<_KeyCapture> createState() => _KeyCaptureState();
}

class _KeyCaptureState extends State<_KeyCapture> {
  final _focusNode = FocusNode(debugLabel: "LivePadKey");

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  void _onFocus() => setState(() {});

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      node.unfocus();
      return KeyEventResult.handled;
    }
    final label = LivePadsController.keyLabel(event.logicalKey);
    if (label == null) return KeyEventResult.ignored;
    widget.onChanged(label);
    node.unfocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body.copyWith(
      fontSize: ToxenMetrics.inputFontSize,
    );
    final isListening = _focusNode.hasFocus;
    final shown = isListening
        ? "Press a key…"
        : widget.value.isEmpty
        ? "None"
        : widget.value;
    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKey,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _focusNode.requestFocus,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: ToxenMetrics.inputPadding,
                  decoration: BoxDecoration(
                    color: colors.surfaceBg,
                    borderRadius: BorderRadius.circular(ToxenMetrics.radius),
                    border: Border.all(
                      color: isListening
                          ? colors.borderFocus
                          : colors.borderPrimary,
                    ),
                  ),
                  child: Text(
                    shown,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.copyWith(
                      color: isListening || widget.value.isEmpty
                          ? colors.textMuted
                          : colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
          ToxenIconButton(
            icon: "x",
            tooltip: "No key",
            subtle: true,
            onPressed: widget.value.isEmpty ? null : () => widget.onChanged(""),
          ),
        ],
      ),
    );
  }
}

/// Reset to defaults on the left; Cancel and Save on the right.
class _Footer extends StatelessWidget {
  const _Footer({required this.draft});

  final ValueNotifier<LivePadLayout> draft;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ToxenButton(
          label: "Reset to defaults",
          icon: "refresh",
          variant: ToxenButtonVariant.outline,
          onPressed: () => draft.value = LivePadLayout.defaults,
        ),
        const Spacer(),
        ToxenButton(
          label: "Cancel",
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        ToxenButton(
          label: "Save",
          variant: ToxenButtonVariant.filled,
          onPressed: () => Navigator.of(context).pop(draft.value),
        ),
      ],
    );
  }
}
