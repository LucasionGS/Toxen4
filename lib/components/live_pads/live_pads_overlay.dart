import "dart:async";
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../../toxen/storyboard/live/live_pad_layout.dart";
import "../music_controls/time_format.dart";
import "../shell/toxen_scope.dart";
import "live_pad_button.dart";
import "live_pads_controller.dart";
import "live_pads_editor.dart";

/// The Live pads grid with its transport, over the background while Live
/// mode is on (`LivePadsController`); nothing otherwise.
///
/// A glass panel like the music controls' pill: Record, Stop, Save to
/// storyboard or Discard with the take's time and event count, Edit pads
/// and Close, over three rows of four pads. Doesn't follow the idle
/// detector, so it stays while the controls fade. [isCompact] is the phone
/// layout: the full width it is given and taller pads.
class LivePadsOverlay extends StatelessWidget {
  /// Creates the overlay.
  const LivePadsOverlay({super.key, this.isCompact = false});

  /// Whether to lay out for a phone.
  final bool isCompact;

  // The desktop grid's width; a phone's grid takes the width it gets
  static const _desktopWidth = 520.0;
  static const _gap = 8.0;
  static const _compactPadHeight = 64.0;

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final controller = services.livePads;
    final window = services.platform.window;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, window]),
      builder: (context, _) {
        if (!controller.isOn || window.isMiniplayer) {
          return const SizedBox.shrink();
        }
        final panel = _GlassPanel(
          isBlurred: !Settings.get(SettingKeys.lowPerformanceMode),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Transport(controller: controller),
              const SizedBox(height: _gap),
              _PadGrid(
                controller: controller,
                padHeight: isCompact
                    ? _compactPadHeight
                    : LivePadButton.defaultHeight,
              ),
            ],
          ),
        );
        if (isCompact) return panel;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _desktopWidth),
            child: panel,
          ),
        );
      },
    );
  }
}

/// The three rows of four pads, lit while their effect runs.
class _PadGrid extends StatelessWidget {
  const _PadGrid({required this.controller, required this.padHeight});

  final LivePadsController controller;
  final double padHeight;

  @override
  Widget build(BuildContext context) {
    final live = controller.live;
    final pads = controller.layout.pads;
    const columns = LivePadLayout.columns;
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        final lit = live.activePadIds;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var row = 0; row * columns < pads.length; row++)
              Padding(
                padding: EdgeInsets.only(
                  top: row == 0 ? 0 : LivePadsOverlay._gap,
                ),
                child: Row(
                  children: [
                    for (var i = row * columns; i < (row + 1) * columns; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: i % columns == 0 ? 0 : LivePadsOverlay._gap,
                          ),
                          child: i < pads.length
                              ? LivePadButton(
                                  pad: pads[i],
                                  isLit: lit.contains(pads[i].id),
                                  height: padHeight,
                                  onDown: () => live.padDown(pads[i]),
                                  onUp: () => live.padUp(pads[i]),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Record, Stop, Save and Discard with the take's state, then Edit pads and
/// Close.
class _Transport extends StatelessWidget {
  const _Transport({required this.controller});

  final LivePadsController controller;

  @override
  Widget build(BuildContext context) {
    final live = controller.live;
    final player = controller.player;
    final colors = context.toxenColors;
    final text = context.toxenText.body.copyWith(
      fontSize: 13,
      color: colors.textSecondary,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([live, player]),
      builder: (context, _) {
        final List<Widget> actions;
        final Widget status;
        if (live.isRecording) {
          actions = [
            ToxenButton(
              label: "Stop",
              icon: "player-stop",
              compact: true,
              onPressed: controller.stopRecording,
            ),
          ];
          status = Row(
            children: [
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: colors.errorColor,
                  shape: BoxShape.circle,
                ),
              ),
              Flexible(
                child: _TakeStatus(
                  controller: controller,
                  style: text,
                  suffix: player.isPlaying ? "" : " · paused, not recording",
                ),
              ),
            ],
          );
        } else if (live.hasTake) {
          actions = [
            ToxenButton(
              label: "Save to storyboard",
              icon: "device-floppy",
              variant: ToxenButtonVariant.filled,
              compact: true,
              onPressed: controller.isSaving
                  ? null
                  : () => unawaited(controller.saveTake()),
            ),
            const SizedBox(width: 6),
            ToxenButton(
              label: "Discard",
              icon: "trash",
              compact: true,
              onPressed: controller.isSaving ? null : controller.discardTake,
            ),
          ];
          status = _TakeStatus(controller: controller, style: text);
        } else {
          final blocker = controller.recordBlocker;
          actions = [
            ToxenButton(
              label: "Record",
              icon: "circle",
              compact: true,
              tooltip: blocker ?? "Record the pads into the song's storyboard",
              onPressed: blocker == null ? controller.startRecording : null,
            ),
          ];
          status = Text(
            blocker ?? "Press the pads or their keys",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text,
          );
        }
        return Row(
          children: [
            ...actions,
            const SizedBox(width: 10),
            Expanded(child: status),
            ToxenIconButton(
              icon: "edit",
              tooltip: "Edit pads",
              subtle: true,
              onPressed: live.isRecording
                  ? null
                  : () => unawaited(showLivePadsEditor(context, controller)),
            ),
            ToxenIconButton(
              icon: "x",
              tooltip: "Close Live pads",
              subtle: true,
              onPressed: controller.close,
            ),
          ],
        );
      },
    );
  }
}

/// "Take 0:12 · 5 events", ticking while the take records.
class _TakeStatus extends StatefulWidget {
  const _TakeStatus({
    required this.controller,
    required this.style,
    this.suffix = "",
  });

  final LivePadsController controller;
  final TextStyle style;
  final String suffix;

  @override
  State<_TakeStatus> createState() => _TakeStatusState();
}

class _TakeStatusState extends State<_TakeStatus> {
  static const _refresh = Duration(milliseconds: 250);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_refresh, (_) {
      if (widget.controller.live.isRecording) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.controller.live;
    final count = live.takeEventCount;
    final label = live.isRecording ? "Recording" : "Take";
    return Text(
      "$label ${formatTimestamp(live.recordingElapsed)} · "
      "${count == 1 ? "1 event" : "$count events"}${widget.suffix}",
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: widget.style,
    );
  }
}

/// The glass behind the grid, as the music controls' pill: the theme's base
/// colour, faint, over a light blur, or denser and flat without
/// [isBlurred] (low performance mode).
class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.isBlurred, required this.child});

  final bool isBlurred;
  final Widget child;

  static const _blurredAlpha = 0.35;
  static const _flatAlpha = 0.6;
  static const _padding = EdgeInsets.fromLTRB(12, 8, 8, 12);

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    const radius = BorderRadius.all(Radius.circular(ToxenMetrics.radiusLg));
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        enabled: isBlurred,
        filter: ui.ImageFilter.blur(
          sigmaX: ToxenMetrics.blurModalOverlay,
          sigmaY: ToxenMetrics.blurModalOverlay,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primaryBg.withValues(
              alpha: isBlurred ? _blurredAlpha : _flatAlpha,
            ),
            borderRadius: radius,
            border: Border.all(color: colors.surfaceBgHover),
          ),
          child: Padding(padding: _padding, child: child),
        ),
      ),
    );
  }
}
