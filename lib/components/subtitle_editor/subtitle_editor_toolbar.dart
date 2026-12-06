import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_action_sheet.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_menu.dart";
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
import "subtitle_editor_metrics.dart";
import "subtitle_style_form.dart";

/// The glass bar on top of the editor: song and file, save, undo and redo,
/// adding cues and style changes, the clipboard, format, global style,
/// transport and the timeline switch (Toxen3 `SubtitleEditor.tsx`;
/// `SUB-10`).
///
/// It only calls back; the editor owns saving and leaving, so the keyboard
/// shortcuts share the same flow.
///
/// On a phone, or when the bar is narrow, only save, undo, redo, add cue and
/// the transport stay in the bar; the clipboard, style changes, global style,
/// format, generate and the timeline switch move into a "more" menu (a bottom
/// sheet on touch, a popup menu on desktop).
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

/// One entry of the "more" menu.
class _Command {
  const _Command({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });

  /// Text of the entry.
  final String label;

  /// Tabler icon name.
  final String icon;

  /// Runs the command; null disables the entry.
  final VoidCallback? onPressed;

  /// Whether the entry is the current choice of a group (the format).
  final bool selected;
}

class _SubtitleEditorToolbarState extends State<SubtitleEditorToolbar> {
  /// Narrowest toolbar that still lays out every control; below it the
  /// secondary controls move into the "more" menu.
  static const _compactBreakpoint = 760.0;
  static const _formatWidth = 112.0;
  static const _rateWidth = 90.0;
  static const _touchRateWidth = 80.0;
  static const _globalStyleWidth = 260.0;

  bool _isGlobalStyleOpen = false;

  SubtitleEditorController get _editor => widget.controller;

  static String _formatLabel(SubtitleFormat format) => switch (format) {
    SubtitleFormat.tst => ".tst (Toxen, full styling)",
    SubtitleFormat.srt => ".srt (SubRip)",
    SubtitleFormat.vtt => ".vtt (WebVTT)",
    SubtitleFormat.lrc => ".lrc (Lyrics)",
  };

  /// The short name of a format, `.tst`, shown in the closed select.
  static String _formatName(SubtitleFormat format) => ".${format.name}";

  void _goToStart() => _editor.host.seek(Duration.zero);

  void _toggleGlobalStyle() =>
      setState(() => _isGlobalStyleOpen = !_isGlobalStyleOpen);

  /// Lets the user pick the format from a sheet, for the touch layout.
  Future<void> _pickFormat() async {
    final format = await showToxenActionSheet<SubtitleFormat>(
      context,
      title: "Subtitle format",
      actions: [
        for (final option in SubtitleFormat.values)
          ToxenActionSheetAction(
            label: _formatLabel(option),
            value: option,
            icon: option == _editor.format ? "check" : null,
          ),
      ],
    );
    if (format != null && mounted) _editor.setFormat(format);
  }

  /// The "more" entries; null entries are dividers. [expandFormats] lists
  /// the formats as entries of their own, [includeBarControls] adds the
  /// timeline switch and go to start, which the phone bar has no room for.
  List<_Command?> _commands({
    required bool expandFormats,
    required bool includeBarControls,
  }) {
    final hasSelection = _editor.selectedUids.isNotEmpty;
    return [
      _Command(
        label: "Add style change",
        icon: "palette",
        onPressed: _editor.addStyleEventAtPlayhead,
      ),
      null,
      _Command(
        label: "Copy selection",
        icon: "copy",
        onPressed: hasSelection ? widget.onCopy : null,
      ),
      _Command(
        label: "Cut selection",
        icon: "scissors",
        onPressed: hasSelection ? widget.onCut : null,
      ),
      _Command(
        label: "Paste at playhead",
        icon: "clipboard",
        onPressed: _editor.clipboardSize > 0 ? widget.onPaste : null,
      ),
      null,
      _Command(
        label: "Global style",
        icon: "settings",
        onPressed: _toggleGlobalStyle,
      ),
      if (expandFormats)
        for (final format in SubtitleFormat.values)
          _Command(
            label: _formatLabel(format),
            icon: "file-text",
            selected: format == _editor.format,
            onPressed: () => _editor.setFormat(format),
          )
      else
        _Command(
          label: "Format: ${_formatName(_editor.format)}",
          icon: "file-text",
          onPressed: _pickFormat,
        ),
      if (widget.onGenerate != null)
        _Command(
          label: "Generate subtitles",
          icon: "badge-cc",
          onPressed: widget.onGenerate,
        ),
      if (includeBarControls) ...[
        null,
        _Command(
          label: "Go to start",
          icon: "player-skip-back",
          onPressed: _goToStart,
        ),
        _Command(
          label: _editor.timelineVisible ? "Hide timeline" : "Show timeline",
          icon: "timeline",
          onPressed: _editor.toggleTimeline,
        ),
      ],
    ];
  }

  Future<void> _openSheet() async {
    final chosen = await showToxenActionSheet<_Command>(
      context,
      title: "More",
      actions: [
        for (final command in _commands(
          expandFormats: false,
          includeBarControls: true,
        ))
          if (command != null)
            ToxenActionSheetAction(
              label: command.label,
              value: command,
              icon: command.icon,
              enabled: command.onPressed != null,
            ),
      ],
    );
    if (chosen == null || !mounted) return;
    chosen.onPressed?.call();
  }

  /// The "more" button: a bottom sheet on touch, a popup menu on desktop.
  Widget _moreButton({required bool isMobile, required double size}) {
    if (isMobile) {
      return ToxenIconButton(
        icon: "dots-vertical",
        size: size,
        iconSize: SubtitleEditorMetrics.touchIconSize,
        tooltip: "More",
        onPressed: _openSheet,
      );
    }
    return ToxenMenu(
      minWidth: 240,
      entries: [
        for (final command in _commands(
          expandFormats: true,
          includeBarControls: false,
        ))
          if (command == null)
            const ToxenMenuDivider()
          else
            ToxenMenuItem(
              label: command.label,
              icon: command.icon,
              selected: command.selected,
              onPressed: command.onPressed,
            ),
      ],
      builder: (context, controller) => ToxenIconButton(
        icon: "dots-vertical",
        size: size,
        tooltip: "More",
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  /// The global style panel floating under [child].
  Widget _globalStylePopover({
    required Widget child,
    required double width,
    bool isCompact = false,
  }) {
    return ToxenPopover(
      open: _isGlobalStyleOpen,
      width: width,
      onDismiss: () => setState(() => _isGlobalStyleOpen = false),
      popoverBuilder: (context) => Padding(
        padding: const EdgeInsets.all(ToxenMetrics.space10),
        // The panel is capped in height, so a tall form scrolls
        child: SingleChildScrollView(
          child: ListenableBuilder(
            listenable: _editor,
            builder: (context, _) => SubtitleStyleForm(
              compact: isCompact,
              style: _editor.globalStyle,
              onChanged: _editor.setGlobalStyle,
            ),
          ),
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = isMobile || constraints.maxWidth < _compactBreakpoint;
        return ListenableBuilder(
          listenable: _editor,
          builder: (context, _) => isCompact
              ? _globalStylePopover(
                  width: constraints.maxWidth,
                  isCompact: true,
                  child: _buildCompact(context, isMobile),
                )
              : _buildWide(context),
        );
      },
    );
  }

  /// Save, the unsaved-changes dot and undo and redo.
  Widget _saveGroup(BuildContext context, {required bool isMobile}) {
    final colors = context.toxenColors;
    final size = isMobile
        ? SubtitleEditorMetrics.touchButtonSize
        : ToxenIconButton.defaultSize;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _touchHeight(
          isMobile,
          ToxenButton(
            label: "Save",
            icon: "device-floppy",
            variant: ToxenButtonVariant.filled,
            compact: true,
            onPressed: widget.onSave,
          ),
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
          size: size,
          tooltip: "Undo (Ctrl+Z)",
          onPressed: _editor.canUndo ? _editor.undo : null,
        ),
        const SizedBox(width: ToxenMetrics.space4),
        ToxenIconButton(
          icon: "arrow-forward-up",
          size: size,
          tooltip: "Redo (Ctrl+Y)",
          onPressed: _editor.canRedo ? _editor.redo : null,
        ),
      ],
    );
  }

  Widget _addCueButton({required bool isMobile}) => _touchHeight(
    isMobile,
    ToxenButton(
      label: "Add cue",
      icon: "plus",
      variant: ToxenButtonVariant.light,
      compact: true,
      onPressed: _editor.addCueAtPlayhead,
    ),
  );

  /// Gives a button the 44 dp height of a touch target on touch layouts.
  static Widget _touchHeight(bool isMobile, Widget button) => isMobile
      ? ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: SubtitleEditorMetrics.touchButtonSize,
          ),
          child: button,
        )
      : button;

  /// Skip to start, play, speed and the playhead time, as separate controls
  /// so the bar can wrap between them.
  List<Widget> _transportItems({required bool isMobile}) {
    final player = ToxenScope.of(context).player;
    final size = isMobile
        ? SubtitleEditorMetrics.touchButtonSize
        : ToxenIconButton.defaultSize;
    return [
      if (!isMobile)
        ToxenIconButton(
          icon: "player-skip-back",
          size: size,
          tooltip: "Go to start",
          onPressed: _goToStart,
        ),
      ListenableBuilder(
        listenable: player,
        builder: (context, _) => ToxenIconButton(
          icon: player.isPlaying ? "player-pause" : "player-play",
          size: size,
          tooltip: "Play/Pause (Space)",
          active: true,
          onPressed: player.toggle,
        ),
      ),
      SizedBox(
        width: isMobile ? _touchRateWidth : _rateWidth,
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
      _PlayheadTime(controller: _editor),
    ];
  }

  Widget _timelineButton({required double size}) => ToxenIconButton(
    icon: "timeline",
    size: size,
    tooltip: "Toggle timeline",
    active: _editor.timelineVisible,
    onPressed: _editor.toggleTimeline,
  );

  /// The phone and narrow-window bar: primary actions and the transport
  /// wrap over a few lines, the rest sits behind the "more" button.
  Widget _buildCompact(BuildContext context, bool isMobile) {
    final size = isMobile
        ? SubtitleEditorMetrics.touchButtonSize
        : ToxenIconButton.defaultSize;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isMobile) ...[
          _Title(name: widget.songName, file: _editor.fileName),
          const SizedBox(height: ToxenMetrics.space8),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: ToxenMetrics.space8,
                runSpacing: ToxenMetrics.space8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _saveGroup(context, isMobile: isMobile),
                  _addCueButton(isMobile: isMobile),
                  ..._transportItems(isMobile: isMobile),
                  if (!isMobile) _timelineButton(size: size),
                  if (isMobile)
                    ToxenIconButton(
                      icon: "door-exit",
                      size: size,
                      iconSize: SubtitleEditorMetrics.touchIconSize,
                      danger: true,
                      tooltip: "Exit",
                      onPressed: widget.onExit,
                    )
                  else
                    _exitButton(),
                ],
              ),
            ),
            const SizedBox(width: ToxenMetrics.space8),
            _moreButton(isMobile: isMobile, size: size),
          ],
        ),
      ],
    );
  }

  Widget _exitButton() => ToxenButton(
    label: "Exit",
    icon: "door-exit",
    variant: ToxenButtonVariant.danger,
    compact: true,
    onPressed: widget.onExit,
  );

  /// The desktop bar: every control, grouped by purpose. The groups wrap
  /// onto a second line when the window is narrower than all of them.
  Widget _buildWide(BuildContext context) {
    final selected = _editor.selectedUids.isNotEmpty;
    return Wrap(
      spacing: ToxenMetrics.space16,
      runSpacing: ToxenMetrics.space8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Title(name: widget.songName, file: _editor.fileName),
        _saveGroup(context, isMobile: false),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _addCueButton(isMobile: false),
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
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            // The closed select shows `.tst`; its menu spells the format out
            SizedBox(
              width: _formatWidth,
              child: ToxenSelect<SubtitleFormat>(
                options: [
                  for (final format in SubtitleFormat.values)
                    ToxenSelectOption(
                      value: format,
                      label: _formatName(format),
                      rowBuilder: (context) => Text(_formatLabel(format)),
                    ),
                ],
                value: _editor.format,
                onChanged: _editor.setFormat,
              ),
            ),
            const SizedBox(width: ToxenMetrics.space8),
            _globalStylePopover(
              width: _globalStyleWidth,
              child: ToxenButton(
                label: "Global style",
                icon: "settings",
                variant: ToxenButtonVariant.light,
                compact: true,
                onPressed: _toggleGlobalStyle,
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
            for (final (index, item) in _transportItems(
              isMobile: false,
            ).indexed)
              Padding(
                padding: EdgeInsets.only(
                  left: index == 0 ? 0 : ToxenMetrics.space8,
                ),
                child: item,
              ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _timelineButton(size: ToxenIconButton.defaultSize),
            const SizedBox(width: ToxenMetrics.space8),
            _exitButton(),
          ],
        ),
      ],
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
