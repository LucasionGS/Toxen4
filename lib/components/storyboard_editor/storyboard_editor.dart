import "dart:async";

import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/storyboard/yaml_dump.dart";
import "../music_controls/time_format.dart";
import "../notifications/notify.dart";
import "editor_toolbar.dart";
import "event_dialog.dart";
import "storyboard_editor_controller.dart";
import "timeline_canvas.dart";

/// The storyboard editor mode's screen over the playing song (Toxen3
/// `StoryboardEditor`, design §1.3 J; `SB-24` to `SB-29`): the control card,
/// the timeline with its time and BPM chips, and the quick-controls help.
///
/// The shell puts it over the background, under the music controls, and it
/// shows while [StoryboardEditorController.active] is set. Its keys (Space,
/// Delete, Ctrl+S, Ctrl+Z, Ctrl+Y, T, numpad 1-9) are handled before the
/// app shortcuts and ignored while a text field has focus.
class StoryboardEditor extends StatelessWidget {
  /// Creates the editor layer.
  const StoryboardEditor({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: StoryboardEditorController.active,
      builder: (context, controller, _) => controller == null
          ? const SizedBox.shrink()
          : _EditorScreen(key: ObjectKey(controller), controller: controller),
    );
  }
}

class _EditorScreen extends StatefulWidget {
  const _EditorScreen({super.key, required this.controller});

  final StoryboardEditorController controller;

  @override
  State<_EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<_EditorScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _focus = FocusNode(debugLabel: "StoryboardEditor");

  StoryboardEditorController get _controller => widget.controller;

  // Numpad keys by position, as Toxen3 reads `e.code`, so Num Lock off works
  static final _numpad = {
    PhysicalKeyboardKey.numpad1: 1,
    PhysicalKeyboardKey.numpad2: 2,
    PhysicalKeyboardKey.numpad3: 3,
    PhysicalKeyboardKey.numpad4: 4,
    PhysicalKeyboardKey.numpad5: 5,
    PhysicalKeyboardKey.numpad6: 6,
    PhysicalKeyboardKey.numpad7: 7,
    PhysicalKeyboardKey.numpad8: 8,
    PhysicalKeyboardKey.numpad9: 9,
  };

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _controller.onFrame())..start();
    _controller.onEditEvent = _openEvent;
    FocusManager.instance.addListener(_reclaimFocus);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (_controller.needsOggWarning) unawaited(_showOggWarning());
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaimFocus);
    _controller.onEditEvent = null;
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Takes focus back when it falls to an ancestor (a field was left), so
  /// the editor's keys keep winning over the app shortcuts.
  void _reclaimFocus() {
    if (!mounted || _focus.hasFocus) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null || !_focus.ancestors.contains(primary)) return;
    _focus.requestFocus();
  }

  void _openEvent(int index, {required bool isNew}) {
    // Opened from the frame callback; push the route after it
    scheduleMicrotask(() async {
      if (!mounted) return;
      await showEventDialog(context, _controller, index, isNew: isNew);
      if (mounted) _focus.requestFocus();
    });
  }

  bool get _isTyping {
    final context = FocusManager.instance.primaryFocus?.context;
    return context?.findAncestorStateOfType<EditableTextState>() != null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_isTyping) return KeyEventResult.ignored;
    final digit = _numpad[event.physicalKey];
    if (digit != null) {
      if (event is KeyUpEvent) {
        _controller.numpadUp(digit);
      } else {
        _controller.numpadDown(digit);
      }
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final isCtrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final isRepeat = event is KeyRepeatEvent;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
        if (!isRepeat) unawaited(_controller.services.player.toggle());
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace:
        _controller.deleteSelectedOrHovered();
      case LogicalKeyboardKey.keyS when isCtrl && !keyboard.isShiftPressed:
        if (!isRepeat) unawaited(_controller.save());
      case LogicalKeyboardKey.keyZ when isCtrl:
        keyboard.isShiftPressed ? _controller.redo() : _controller.undo();
      case LogicalKeyboardKey.keyY when isCtrl:
        _controller.redo();
      case LogicalKeyboardKey.keyT when !isCtrl:
        if (!isRepeat) _controller.tapTempo();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// "Storyboard Warning": timing is only precise with Ogg. Cancel leaves
  /// the editor; desktop offers Convert to .OGG.
  Future<void> _showOggWarning() async {
    final canConvert = _controller.services.platform.mediaTools.canTranscode;
    await showToxenModal<void>(
      context,
      title: "Storyboard Warning",
      dismissible: false,
      builder: (context) =>
          _OggWarning(controller: _controller, canConvert: canConvert),
    );
    if (mounted) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final padding = isMobile ? 12.0 : 24.0;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Container(
        margin: EdgeInsets.zero,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            const BoxShadow(
              color: Color(0x66000000),
              blurRadius: 60,
              offset: Offset(0, 20),
            ),
            BoxShadow(
              color: context.toxenColors.accentColor.withValues(alpha: 0.2),
              spreadRadius: 1,
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    EditorToolbar(controller: _controller),
                    SizedBox(height: padding),
                    Listener(
                      onPointerDown: (_) => _focus.requestFocus(),
                      child: _CanvasContainer(controller: _controller),
                    ),
                    if (isMobile) ...[
                      SizedBox(height: padding),
                      const _HelpOverlay(isTouch: true),
                    ],
                  ],
                ),
              ),
            ),
            if (!isMobile)
              const Positioned(
                right: 16,
                bottom: 16,
                child: _HelpOverlay(isTouch: false),
              ),
          ],
        ),
      ),
    );
  }
}

/// The ".canvas-container": the timeline in a bordered card with the time
/// and BPM chips over it.
class _CanvasContainer extends StatelessWidget {
  const _CanvasContainer({required this.controller});

  final StoryboardEditorController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.secondaryBg, colors.tertiaryBg],
        ),
        border: Border.all(color: colors.borderPrimary, width: 2),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 32,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            TimelineCanvas(controller: controller),
            // `::before`: a 2 px accent line fading out to both sides
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 2,
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          colors.accentColor.withValues(alpha: 0),
                          colors.accentColor,
                          colors.accentColor.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: IgnorePointer(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 4,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: controller.frame,
                      builder: (context, _, _) => _TimeChip(
                        icon: "clock",
                        playing: controller.services.player.isPlaying,
                        text:
                            "Timeline: ${formatTimestamp(controller.songTime, showMs: true)}",
                      ),
                    ),
                    ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) => _TimeChip(
                        icon: "music",
                        text:
                            "BPM: ${dumpYamlNumber(controller.bpm)} | Offset: "
                            "${(controller.bpmOffset.inMicroseconds / 1e6).toStringAsFixed(3)}s"
                            " | Zoom: ${(controller.zoom * 100).round()}%",
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A dark glass chip with an icon, in mono accent text (`.time-marker`).
class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.icon, required this.text, this.playing});

  final String icon;
  final String text;

  /// Shows ▶ or ⏸ before the text when set.
  final bool? playing;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final playing = this.playing;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xE60C0C0F), Color(0xE6121218)],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.accentColorDim),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ToxenIcon(icon, size: 10, color: colors.accentColor),
          if (playing != null)
            ToxenIcon(
              playing ? "player-play" : "player-pause",
              size: 9,
              color: colors.accentColor,
            ),
          Text(
            text,
            style: TextStyle(
              fontFamily: "JetBrains Mono",
              fontFamilyFallback: const ["Consolas", "monospace"],
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
              color: colors.accentColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Quick Controls": the editor's mouse and keyboard controls, or the touch
/// gestures on mobile (`.help-overlay`).
class _HelpOverlay extends StatelessWidget {
  const _HelpOverlay({required this.isTouch});

  final bool isTouch;

  static const _mouse = [
    ("Spacebar", "Play/Pause"),
    ("Left Click + Drag", "Select/Create"),
    ("Right Click", "Set Time"),
    ("Middle Click + Drag", "Move Event"),
    ("Scroll Wheel", "Zoom"),
    ("Ctrl + Scroll", "Scrub Time"),
    ("Delete", "Delete Event"),
    ("Ctrl+S", "Save"),
    ("Ctrl+Z / Ctrl+Y", "Undo/Redo"),
    ("Numpad 1-9", "Corner Events"),
  ];

  static const _touch = [
    ("Drag", "Select/Create"),
    ("Tap Event", "Edit Event"),
    ("Drag Event Edge", "Resize"),
    ("Long Press Event + Drag", "Move Event"),
    ("Long Press", "Set Time"),
    ("Pinch", "Zoom"),
    ("Two-Finger Drag", "Scrub Time"),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final rows = isTouch ? _touch : _mouse;
    return Container(
      constraints: const BoxConstraints(maxWidth: 300),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xE60C0C0F), Color(0xE6121218)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.accentColorDim),
        boxShadow: [
          const BoxShadow(
            color: Color(0x66000000),
            blurRadius: 32,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: colors.accentColor.withValues(alpha: 0.1),
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              "⚡ Quick Controls",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.accentColor,
              ),
            ),
          ),
          for (final (description, key) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(
                      description,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 60),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accentColorDim,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      key.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: "JetBrains Mono",
                        fontFamilyFallback: const ["Consolas", "monospace"],
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: colors.accentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The body of the "Storyboard Warning" modal, with its buttons.
class _OggWarning extends StatefulWidget {
  const _OggWarning({required this.controller, required this.canConvert});

  final StoryboardEditorController controller;
  final bool canConvert;

  @override
  State<_OggWarning> createState() => _OggWarningState();
}

class _OggWarningState extends State<_OggWarning> {
  bool _isConverting = false;

  Future<void> _convert() async {
    setState(() => _isConverting = true);
    final isDone = await widget.controller.convertToOgg();
    if (!mounted) return;
    setState(() => _isConverting = false);
    if (!isDone) return;
    Navigator.of(context).pop();
    Notify.log("Converted to .OGG", expiresIn: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text(
          "Storyboard works optimially with .ogg files. Precise timing may "
          "not be accurate with other file types.",
        ),
        const Text("Would you like to continue?"),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ToxenButton(
              label: "Cancel",
              variant: ToxenButtonVariant.danger,
              onPressed: _isConverting
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.controller.close();
                    },
            ),
            ToxenButton(
              label: "Continue",
              variant: ToxenButtonVariant.filled,
              onPressed: _isConverting
                  ? null
                  : () => Navigator.of(context).pop(),
            ),
            if (widget.canConvert)
              ToxenButton(
                label: _isConverting ? "Converting..." : "Convert to .OGG",
                variant: ToxenButtonVariant.filled,
                onPressed: _isConverting ? null : () => unawaited(_convert()),
              ),
          ],
        ),
      ],
    );
  }
}
