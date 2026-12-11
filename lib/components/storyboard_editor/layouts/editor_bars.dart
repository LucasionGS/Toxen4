import "dart:async";
import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_action_sheet.dart";
import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_icon_button.dart";
import "../../../theme/kit/toxen_menu.dart";
import "../../../theme/kit/toxen_slider.dart";
import "../../../theme/kit/toxen_tooltip.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_layout_scope.dart";
import "../../music_controls/time_format.dart";
import "../../notifications/notify.dart";
import "../generate/generate_dialog.dart";
import "../model/editor_viewport.dart";
import "../storyboard_editor_session.dart";
import "../tempo/grid_buttons.dart";
import "../tempo/tempo_panel.dart";
import "editor_dialogs.dart";

/// The undo and redo buttons, with the step they would undo as the tooltip.
List<Widget> _historyButtons(
  StoryboardEditorSession session, {
  double size = ToxenIconButton.defaultSize,
}) {
  final history = session.state.history;
  final undo = history.undoLabel;
  final redo = history.redoLabel;
  return [
    ToxenIconButton(
      icon: "arrow-back-up",
      tooltip: undo == null ? "Undo" : "Undo $undo",
      size: size,
      onPressed: history.canUndo ? session.state.undo : null,
    ),
    ToxenIconButton(
      icon: "arrow-forward-up",
      tooltip: redo == null ? "Redo" : "Redo $redo",
      size: size,
      onPressed: history.canRedo ? session.state.redo : null,
    ),
  ];
}

/// The dot beside the title while there are unsaved changes.
class _UnsavedDot extends StatelessWidget {
  const _UnsavedDot();

  @override
  Widget build(BuildContext context) {
    return ToxenTooltip(
      message: "Unsaved changes",
      child: Container(
        key: const ValueKey("unsaved-dot"),
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: context.toxenColors.warningColor,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// The song's name under the "Storyboard" title.
class _EditorTitle extends StatelessWidget {
  const _EditorTitle({required this.session});

  final StoryboardEditorSession session;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Flexible(
              child: Text(
                "Storyboard",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListenableBuilder(
              listenable: session.state,
              builder: (context, _) => session.state.isDirty
                  ? const _UnsavedDot()
                  : const SizedBox.shrink(),
            ),
          ],
        ),
        Text(
          session.host.song.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: colors.textMuted, fontSize: 12),
        ),
      ],
    );
  }
}

/// The surface the bars sit on: the secondary background with a hairline
/// under it.
class _BarSurface extends StatelessWidget {
  const _BarSurface({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryBg,
        border: Border(bottom: BorderSide(color: colors.borderPrimary)),
      ),
      child: SizedBox(height: height, child: child),
    );
  }
}

/// The desktop top bar: ✕ Close · song title · ● unsaved · ↶ ↷ (with
/// `EditorHistory.undoLabel` tooltips) · Save, then on the right
/// "Generate" (`showGenerateStoryboard`) · `TempoButton` · `SnapButton` · ?
/// (`showShortcutSheet`).
class EditorTopBar extends StatelessWidget {
  /// Creates the bar.
  const EditorTopBar({super.key, required this.session, required this.onClose});

  final StoryboardEditorSession session;
  final VoidCallback onClose;

  /// The window width from which the Generate button shows its label.
  static const _generateLabelWidth = 1000.0;

  @override
  Widget build(BuildContext context) {
    final isTouch = ToxenLayoutScope.isMobileOf(context);
    return _BarSurface(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: ListenableBuilder(
          listenable: Listenable.merge([session, session.state]),
          builder: (context, _) => Row(
            spacing: 6,
            children: [
              ToxenIconButton(icon: "x", tooltip: "Close", onPressed: onClose),
              const SizedBox(width: 6),
              Flexible(child: _EditorTitle(session: session)),
              const SizedBox(width: 6),
              ..._historyButtons(session),
              ToxenButton(
                label: session.isSaving ? "Saving..." : "Save",
                icon: "device-floppy",
                variant: ToxenButtonVariant.filled,
                compact: true,
                onPressed: session.isSaving || !session.isLoaded
                    ? null
                    : () => unawaited(session.save()),
              ),
              const Spacer(),
              ToxenButton(
                key: const ValueKey("generate-button"),
                label: MediaQuery.sizeOf(context).width >= _generateLabelWidth
                    ? "Generate"
                    : null,
                icon: "wand",
                variant: ToxenButtonVariant.light,
                compact: true,
                tooltip: "Generate a storyboard from the music",
                onPressed: session.isLoaded
                    ? () => unawaited(showGenerateStoryboard(context, session))
                    : null,
              ),
              TempoButton(session: session),
              SnapButton(session: session),
              ToxenIconButton(
                icon: "help",
                tooltip: "Keyboard shortcuts (?)",
                onPressed: () =>
                    unawaited(showShortcutSheet(context, isTouch: isTouch)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _MenuAction { generate, tempo, convert, help }

/// The phone app bar: ← (close) · "Storyboard" over the song title, then ↶
/// ↷ 💾 and ⋮. The ⋮ menu has "Generate storyboard"
/// (`showGenerateStoryboard`), "BPM & grid" (`showTempoSheet`), "Convert to
/// .ogg" (when `host.canConvertToOgg`) and "Help" (`showShortcutSheet` with
/// touch gestures).
class MobileEditorAppBar extends StatelessWidget {
  /// Creates the bar.
  const MobileEditorAppBar({
    super.key,
    required this.session,
    required this.onClose,
  });

  final StoryboardEditorSession session;
  final VoidCallback onClose;

  static const _buttonSize = 40.0;

  Future<void> _openMenu(BuildContext context) async {
    final isTouch = ToxenLayoutScope.isMobileOf(context);
    final action = await showToxenActionSheet<_MenuAction>(
      context,
      title: "Storyboard",
      actions: [
        const ToxenActionSheetAction(
          label: "Generate storyboard",
          value: _MenuAction.generate,
          icon: "wand",
        ),
        const ToxenActionSheetAction(
          label: "BPM & grid",
          value: _MenuAction.tempo,
          icon: "metronome",
        ),
        if (session.host.canConvertToOgg)
          const ToxenActionSheetAction(
            label: "Convert to .ogg",
            value: _MenuAction.convert,
            icon: "music",
          ),
        const ToxenActionSheetAction(
          label: "Help",
          value: _MenuAction.help,
          icon: "help",
        ),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _MenuAction.generate:
        await showGenerateStoryboard(context, session);
      case _MenuAction.tempo:
        await showTempoSheet(context, session);
      case _MenuAction.convert:
        if (await session.host.convertToOgg()) {
          Notify.log(
            "Converted to .OGG",
            expiresIn: const Duration(seconds: 2),
          );
        }
      case _MenuAction.help:
        await showShortcutSheet(context, isTouch: isTouch);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _BarSurface(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ListenableBuilder(
          listenable: Listenable.merge([session, session.state]),
          builder: (context, _) => Row(
            children: [
              ToxenIconButton(
                icon: "arrow-left",
                tooltip: "Close",
                size: _buttonSize,
                subtle: true,
                onPressed: onClose,
              ),
              const SizedBox(width: 6),
              Expanded(child: _EditorTitle(session: session)),
              ..._historyButtons(session, size: _buttonSize),
              ToxenIconButton(
                icon: "device-floppy",
                tooltip: "Save",
                size: _buttonSize,
                active: session.state.isDirty,
                onPressed: session.isSaving || !session.isLoaded
                    ? null
                    : () => unawaited(session.save()),
              ),
              ToxenIconButton(
                icon: "dots-vertical",
                tooltip: "More",
                size: _buttonSize,
                onPressed: () => unawaited(_openMenu(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The transport row. Desktop: ⏮ ▶ ⏭ · time / length · speed menu (0.5×
/// to 2×) · zoom − slider + · follow toggle. Compact (phone): a big ▶,
/// the time, then `SnapButton(isCompact)` · speed · follow.
///
/// The time rebuilds on `session.frame`, the zoom slider and the follow
/// toggle on `state.viewport` (which notifies every frame while following),
/// and the rest on `host.playbackChanges`. ⏮ and ⏭ jump to the previous or
/// next event start, or the song start or end.
class TransportBar extends StatelessWidget {
  /// Creates the row.
  const TransportBar({
    super.key,
    required this.session,
    this.isCompact = false,
  });

  final StoryboardEditorSession session;
  final bool isCompact;

  /// The playback speeds of the speed menu.
  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  /// How near a start still counts as "here" for ⏮.
  static const _previousSlackMs = 100.0;

  static String speedLabel(double rate) =>
      rate == rate.roundToDouble() ? "${rate.round()}x" : "${rate}x";

  double get _positionMs => session.host.position.inMicroseconds / 1000;

  void _previous() {
    final limit = _positionMs - _previousSlackMs;
    var target = 0.0;
    for (final event in session.state.document.events) {
      if (event.startMs >= limit) break;
      target = event.startMs;
    }
    unawaited(session.seek(_ms(target)));
  }

  void _next() {
    final limit = _positionMs + 1;
    for (final event in session.state.document.events) {
      if (event.startMs > limit) {
        unawaited(session.seek(_ms(event.startMs)));
        return;
      }
    }
    final end = session.host.duration;
    unawaited(
      session.seek(end > Duration.zero ? end : session.state.document.end),
    );
  }

  static Duration _ms(double ms) => Duration(microseconds: (ms * 1000).round());

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final host = session.host;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.borderPrimary)),
      ),
      child: SizedBox(
        height: isCompact ? 56 : 48,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 12),
          child: ListenableBuilder(
            listenable: host.playbackChanges,
            builder: (context, _) =>
                isCompact ? _compact(context) : _wide(context),
          ),
        ),
      ),
    );
  }

  Widget _time(BuildContext context) {
    final colors = context.toxenColors;
    return ValueListenableBuilder<int>(
      valueListenable: session.frame,
      builder: (context, _, _) => Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: formatTimestamp(session.host.position, showMs: true),
              style: TextStyle(color: colors.textPrimary),
            ),
            TextSpan(
              text: " / ${formatTimestamp(session.host.duration)}",
              style: TextStyle(color: colors.textMuted),
            ),
          ],
        ),
        maxLines: 1,
        style: const TextStyle(
          fontFamily: "JetBrains Mono",
          fontFamilyFallback: ["Consolas", "monospace"],
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _speed() {
    final rate = session.host.playbackRate;
    return ToxenMenu(
      minWidth: 100,
      entries: [
        for (final speed in speeds)
          ToxenMenuItem(
            label: speedLabel(speed),
            selected: speed == rate,
            onPressed: () => session.host.playbackRate = speed,
          ),
      ],
      builder: (context, controller) => Tooltip(
        message: "Playback speed",
        child: ToxenButton(
          label: speedLabel(rate),
          compact: true,
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
    );
  }

  Widget _follow(double size) {
    final viewport = session.state.viewport;
    return ListenableBuilder(
      listenable: viewport,
      builder: (context, _) => ToxenIconButton(
        icon: "arrow-autofit-right",
        tooltip: "Follow the playhead (F)",
        size: size,
        active: viewport.isFollowing,
        onPressed: () => viewport.isFollowing = !viewport.isFollowing,
      ),
    );
  }

  Widget _playButton({required double size}) {
    final isPlaying = session.host.isPlaying;
    return ToxenIconButton(
      icon: isPlaying ? "player-pause" : "player-play",
      tooltip: isPlaying ? "Pause (Space)" : "Play (Space)",
      size: size,
      iconSize: size * 0.5,
      active: true,
      onPressed: () => unawaited(session.togglePlay()),
    );
  }

  /// Below this width the wide row drops its zoom slider, and below
  /// [_minZoomButtonsWidth] the zoom buttons too, so the row fits beside
  /// the inspector on narrow wide layouts (an unfolded foldable).
  static const _minSliderWidth = 600.0;
  static const _minZoomButtonsWidth = 470.0;

  Widget _wide(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => _wideRow(
        context,
        hasSlider: constraints.maxWidth >= _minSliderWidth,
        hasZoomButtons: constraints.maxWidth >= _minZoomButtonsWidth,
      ),
    );
  }

  Widget _wideRow(
    BuildContext context, {
    required bool hasSlider,
    required bool hasZoomButtons,
  }) {
    final viewport = session.state.viewport;
    // The zoom slider runs on the log of the zoom, so each step is a
    // similar factor
    final minZoom = -math.log(EditorViewport.maxMsPerPx);
    final maxZoom = -math.log(EditorViewport.minMsPerPx);
    return Row(
      spacing: 6,
      children: [
        ToxenIconButton(
          icon: "player-skip-back",
          tooltip: "Previous event (Home: start)",
          onPressed: _previous,
        ),
        _playButton(size: 36),
        ToxenIconButton(
          icon: "player-skip-forward",
          tooltip: "Next event",
          onPressed: _next,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: _time(context)),
        ),
        const Spacer(),
        _speed(),
        const SizedBox(width: 6),
        if (hasZoomButtons)
          ToxenIconButton(
            icon: "zoom-out",
            tooltip: "Zoom out (-)",
            onPressed: () => viewport.zoomBy(EditorViewport.zoomStep),
          ),
        if (hasSlider)
          SizedBox(
            width: 120,
            child: ListenableBuilder(
              listenable: viewport,
              builder: (context, _) => ToxenSlider(
                value: (-math.log(viewport.msPerPx)).clamp(minZoom, maxZoom),
                min: minZoom,
                max: maxZoom,
                onChanged: (value) =>
                    viewport.zoomBy(math.exp(-value) / viewport.msPerPx),
              ),
            ),
          ),
        if (hasZoomButtons)
          ToxenIconButton(
            icon: "zoom-in",
            tooltip: "Zoom in (+)",
            onPressed: () => viewport.zoomBy(1 / EditorViewport.zoomStep),
          ),
        _follow(ToxenIconButton.defaultSize),
      ],
    );
  }

  Widget _compact(BuildContext context) {
    return Row(
      spacing: 6,
      children: [
        _playButton(size: 48),
        Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: _time(context)),
        ),
        const Spacer(),
        SnapButton(session: session, isCompact: true),
        _speed(),
        _follow(40),
      ],
    );
  }
}
