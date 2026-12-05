import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_popover.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_timestamp.dart";
import "../../toxen/subtitles/subtitle_track.dart";
import "../shell/toxen_scope.dart";
import "subtitle_editor_controller.dart";
import "subtitle_style_form.dart";

/// The glass bar on top of the editor: song and file, save, undo and redo,
/// adding cues and style changes, the clipboard, format, global style,
/// transport and the timeline switch (Toxen3 `SubtitleEditor.tsx`;
/// `SUB-10`).
///
/// It only calls back; the editor owns saving and leaving, so the keyboard
/// shortcuts share the same flow.
class SubtitleEditorToolbar extends StatefulWidget {
  /// Creates the toolbar for [controller].
  const SubtitleEditorToolbar({
    super.key,
    required this.controller,
    required this.songName,
    required this.playbackRate,
    required this.onPlaybackRateChanged,
    required this.onSave,
    required this.onExit,
    required this.onCopy,
    required this.onCut,
    required this.onPaste,
    this.onGenerate,
  });

  /// The editor.
  final SubtitleEditorController controller;

  /// Display name of the song.
  final String songName;

  /// Playback speed shown in the speed select.
  final double playbackRate;

  /// Called when a speed is picked.
  final ValueChanged<double> onPlaybackRateChanged;

  /// Called by Save.
  final VoidCallback onSave;

  /// Called by Exit.
  final VoidCallback onExit;

  /// Called by the copy button.
  final VoidCallback onCopy;

  /// Called by the cut button.
  final VoidCallback onCut;

  /// Called by the paste button.
  final VoidCallback onPaste;

  /// Generates subtitles with Whisper (`SUB-17`). No button shows while this
  /// is null; the desktop tools step supplies it.
  final VoidCallback? onGenerate;

  /// The speeds the speed select offers.
  static const playbackRates = [0.25, 0.5, 0.75, 1.0];

  @override
  State<SubtitleEditorToolbar> createState() => _SubtitleEditorToolbarState();
}

class _SubtitleEditorToolbarState extends State<SubtitleEditorToolbar> {
  static const _formatWidth = 200.0;
  static const _rateWidth = 90.0;
  static const _globalStyleWidth = 260.0;

  bool _isGlobalStyleOpen = false;

  SubtitleEditorController get _editor => widget.controller;

  static String _formatLabel(SubtitleFormat format) => switch (format) {
    SubtitleFormat.tst => ".tst (Toxen, full styling)",
    SubtitleFormat.srt => ".srt (SubRip)",
    SubtitleFormat.vtt => ".vtt (WebVTT)",
    SubtitleFormat.lrc => ".lrc (Lyrics)",
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final player = ToxenScope.of(context).player;
    return ListenableBuilder(
      listenable: _editor,
      builder: (context, _) {
        final selected = _editor.selectedUids.isNotEmpty;
        return Wrap(
          spacing: ToxenMetrics.space12,
          runSpacing: ToxenMetrics.space8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!isMobile)
              _Title(name: widget.songName, file: _editor.fileName),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToxenButton(
                  label: "Save",
                  icon: "device-floppy",
                  variant: ToxenButtonVariant.filled,
                  compact: true,
                  onPressed: widget.onSave,
                ),
                if (_editor.isDirty)
                  Padding(
                    padding: const EdgeInsets.only(left: ToxenMetrics.space8),
                    child: ToxenTooltip(
                      message: "Unsaved changes",
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors.warningColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: ToxenMetrics.space8),
                ToxenIconButton(
                  icon: "arrow-back-up",
                  tooltip: "Undo (Ctrl+Z)",
                  onPressed: _editor.canUndo ? _editor.undo : null,
                ),
                const SizedBox(width: ToxenMetrics.space4),
                ToxenIconButton(
                  icon: "arrow-forward-up",
                  tooltip: "Redo (Ctrl+Y)",
                  onPressed: _editor.canRedo ? _editor.redo : null,
                ),
                const SizedBox(width: ToxenMetrics.space8),
                ToxenButton(
                  label: "Add cue",
                  icon: "plus",
                  variant: ToxenButtonVariant.light,
                  compact: true,
                  onPressed: _editor.addCueAtPlayhead,
                ),
                const SizedBox(width: ToxenMetrics.space8),
                ToxenTooltip(
                  message:
                      "Add a style change at the playhead. Applies to all "
                      "following lines until the next style change (.tst "
                      "only).",
                  child: ToxenButton(
                    label: "Add style",
                    icon: "palette",
                    variant: ToxenButtonVariant.light,
                    compact: true,
                    onPressed: _editor.addStyleEventAtPlayhead,
                  ),
                ),
                const SizedBox(width: ToxenMetrics.space8),
                ToxenIconButton(
                  icon: "copy",
                  tooltip: "Copy selection (Ctrl+C)",
                  onPressed: selected ? widget.onCopy : null,
                ),
                const SizedBox(width: ToxenMetrics.space4),
                ToxenIconButton(
                  icon: "scissors",
                  tooltip: "Cut selection (Ctrl+X)",
                  onPressed: selected ? widget.onCut : null,
                ),
                const SizedBox(width: ToxenMetrics.space4),
                ToxenIconButton(
                  icon: "clipboard",
                  tooltip: "Paste at playhead (Ctrl+V)",
                  onPressed: _editor.clipboardSize > 0 ? widget.onPaste : null,
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: _formatWidth,
                  child: ToxenSelect<SubtitleFormat>(
                    options: [
                      for (final format in SubtitleFormat.values)
                        ToxenSelectOption(
                          value: format,
                          label: _formatLabel(format),
                        ),
                    ],
                    value: _editor.format,
                    onChanged: _editor.setFormat,
                  ),
                ),
                const SizedBox(width: ToxenMetrics.space8),
                ToxenPopover(
                  open: _isGlobalStyleOpen,
                  width: _globalStyleWidth,
                  onDismiss: () => setState(() => _isGlobalStyleOpen = false),
                  popoverBuilder: (context) => Padding(
                    padding: const EdgeInsets.all(ToxenMetrics.space10),
                    child: ListenableBuilder(
                      listenable: _editor,
                      builder: (context, _) => SubtitleStyleForm(
                        style: _editor.globalStyle,
                        onChanged: _editor.setGlobalStyle,
                      ),
                    ),
                  ),
                  child: ToxenButton(
                    label: "Global style",
                    icon: "settings",
                    variant: ToxenButtonVariant.light,
                    compact: true,
                    onPressed: () => setState(
                      () => _isGlobalStyleOpen = !_isGlobalStyleOpen,
                    ),
                  ),
                ),
                if (widget.onGenerate != null) ...[
                  const SizedBox(width: ToxenMetrics.space8),
                  ToxenButton(
                    label: "Generate",
                    icon: "badge-cc",
                    variant: ToxenButtonVariant.light,
                    compact: true,
                    onPressed: widget.onGenerate,
                  ),
                ],
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToxenIconButton(
                  icon: "player-skip-back",
                  tooltip: "Go to start",
                  onPressed: () => _editor.host.seek(Duration.zero),
                ),
                const SizedBox(width: ToxenMetrics.space8),
                ListenableBuilder(
                  listenable: player,
                  builder: (context, _) => ToxenIconButton(
                    icon: player.isPlaying ? "player-pause" : "player-play",
                    tooltip: "Play/Pause (Space)",
                    active: true,
                    onPressed: player.toggle,
                  ),
                ),
                const SizedBox(width: ToxenMetrics.space8),
                SizedBox(
                  width: _rateWidth,
                  child: ToxenSelect<double>(
                    options: [
                      for (final rate in SubtitleEditorToolbar.playbackRates)
                        ToxenSelectOption(
                          value: rate,
                          label: "${rate == 1 ? "1" : rate}x",
                        ),
                    ],
                    value: widget.playbackRate,
                    onChanged: widget.onPlaybackRateChanged,
                  ),
                ),
                const SizedBox(width: ToxenMetrics.space8),
                _PlayheadTime(controller: _editor),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToxenIconButton(
                  icon: "timeline",
                  tooltip: "Toggle timeline",
                  active: _editor.timelineVisible,
                  onPressed: _editor.toggleTimeline,
                ),
                const SizedBox(width: ToxenMetrics.space8),
                ToxenButton(
                  label: "Exit",
                  icon: "door-exit",
                  variant: ToxenButtonVariant.danger,
                  compact: true,
                  onPressed: widget.onExit,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.name, required this.file});

  final String name;
  final String file;

  static const _maxWidth = 220.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            file,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textMuted,
              fontFamily: "monospace",
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// The playhead as `mm:ss.mmm` in a chip.
class _PlayheadTime extends StatelessWidget {
  const _PlayheadTime({required this.controller});

  final SubtitleEditorController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: controller.host.positionChanges,
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x59000000),
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          border: Border.all(color: colors.accentColorDim),
        ),
        child: Text(
          formatEditorTimestamp(controller.host.position),
          style: TextStyle(
            color: colors.accentColor,
            fontFamily: "monospace",
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}
