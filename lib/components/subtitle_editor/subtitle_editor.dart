import "dart:async";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/platform/media_tools.dart";
import "../../toxen/subtitles/whisper_subtitles.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "subtitle_cue_list.dart";
import "subtitle_editor_controller.dart";
import "subtitle_editor_host.dart";
import "subtitle_editor_toolbar.dart";
import "subtitle_timeline.dart";

/// The fullscreen subtitle editor, shown over the background while the shell
/// is in `InteractionMode.subtitlesEditor` (Toxen3 `SubtitleEditor.tsx`;
/// `SUB-10`, `KEY-20`).
///
/// Layout: the toolbar on top, the cue list on the left, the live subtitle
/// preview on the right (the running subtitles sit above the timeline) and
/// the timeline along the bottom. Keys: Ctrl+S saves, Ctrl+Z, Ctrl+Y and
/// Ctrl+Shift+Z undo and redo, A adds a cue at the playhead, Ctrl+A selects
/// all, Ctrl+C, X and V use the clipboard, `[` and `]` set the selected
/// cue's start and end to the playhead, Delete removes the selection, the
/// arrows seek (Shift: 5 s) and Esc clears the selection, then exits. All
/// but Ctrl+S ignore the keys while a text field has focus.
///
/// Reads `ToxenScope.of(context)`. Opens the song that plays now and locks
/// the player to it until the editor is left.
class SubtitleEditor extends StatefulWidget {
  /// Creates the editor.
  const SubtitleEditor({super.key});

  @override
  State<SubtitleEditor> createState() => _SubtitleEditorState();
}

class _SubtitleEditorState extends State<SubtitleEditor> {
  static const _seekStep = Duration(seconds: 1);
  static const _seekStepLarge = Duration(seconds: 5);
  static const _listWidth = 440.0;
  static const _listMaxFraction = 0.45;
  static const _timelineHeight = 150.0;
  static const _timelineHeightMobile = 110.0;
  static const _copyToastDuration = Duration(milliseconds: 1500);

  SubtitleEditorController? _editor;
  MusicPlayerController? _player;
  double _playbackRate = 1;
  bool _isConfirming = false;
  bool _hasSetUp = false;

  /// The running Whisper transcription's token, or null.
  ToolCancelToken? _generating;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasSetUp) return;
    _hasSetUp = true;
    final services = ToxenScope.of(context);
    final song = services.player.current;
    if (song == null) {
      Notify.error("No song is currently playing.");
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) services.shell.setMode(InteractionMode.player);
      });
      return;
    }
    _player = services.player;
    services.player.editorLock = (
      song: song,
      message:
          "You are currently editing subtitles. Please save or cancel your "
          "changes.",
    );
    final editor = SubtitleEditorController(
      song: song,
      host: PlayerSubtitleEditorHost(
        player: services.player,
        subtitles: services.subtitles,
      ),
      timelineVisible: !ToxenLayoutScope.isMobileOf(context),
    );
    _editor = editor;
    unawaited(_start(editor));
  }

  Future<void> _start(SubtitleEditorController editor) async {
    await editor.start();
    if (!mounted) return;
    final warnings = editor.loadWarnings;
    if (warnings.isNotEmpty) {
      Notify.warn(
        "Some of ${editor.fileName} couldn't be read and is missing here "
        "(${warnings.first}). Saving drops it.",
      );
    }
  }

  @override
  void dispose() {
    _generating?.cancel();
    _player?.editorLock = null;
    _editor?.dispose();
    super.dispose();
  }

  //#region Actions

  Future<void> _save() async {
    final editor = _editor;
    if (editor == null || _isConfirming) return;
    final warnings = editor.saveWarnings;
    if (warnings.isNotEmpty) {
      _isConfirming = true;
      final proceed = await confirmToxen(
        context,
        title: "Save with limitations",
        message: warnings.join("\n\n"),
        confirmLabel: "Save anyway",
      );
      _isConfirming = false;
      if (!proceed || !mounted) return;
    }
    await editor.save();
  }

  /// Transcribes the song with Whisper (`SUB-17`) and puts the result in
  /// the editor, after asking when there are cues that it would replace.
  Future<void> _generate() async {
    final editor = _editor;
    final tools = ToxenScope.of(context).platform.mediaTools;
    if (editor == null || _isConfirming || _generating != null) return;
    await tools.findWhisper();
    if (!tools.canTranscribe) {
      Notify.error(
        "Whisper not found. Install it with `pip install openai-whisper` "
        "and make sure it's on your PATH, then restart Toxen.",
      );
      return;
    }
    if (!mounted) return;
    if (editor.cues.isNotEmpty) {
      _isConfirming = true;
      final proceed = await confirmToxen(
        context,
        title: "Generate subtitles",
        message:
            "Whisper's subtitles replace the cues in the editor. You can "
            "undo this.",
        confirmLabel: "Generate",
      );
      _isConfirming = false;
      if (!proceed || !mounted) return;
    }
    final cancel = ToolCancelToken();
    setState(() => _generating = cancel);
    final toast = Notify.notify(
      title: "Whisper",
      message:
          "Transcribing with Whisper... This may take a while depending on "
          "the audio length.",
      expiresIn: null,
      disableClose: true,
      progress: 0,
    );
    try {
      final srt = await WhisperSubtitles.transcribe(
        editor.song,
        tools,
        onProgress: (fraction) => toast.update(progress: fraction),
        cancel: cancel,
      );
      editor.replaceWithSrt(srt);
      Notify.log(
        "Transcription completed. Check the cues, then save.",
        expiresIn: const Duration(seconds: 4),
      );
    } on MediaToolsCancelled {
      // The user stopped it.
    } on ToxenException catch (error) {
      Notify.error("Whisper transcription failed: ${error.message}");
    } finally {
      toast.close();
      if (mounted) setState(() => _generating = null);
    }
  }

  Future<void> _exit() async {
    final editor = _editor;
    if (editor == null || _isConfirming) return;
    if (editor.isDirty) {
      _isConfirming = true;
      final discard = await confirmToxen(
        context,
        title: "Discard changes?",
        message: "You have unsaved subtitle changes. Exit without saving?",
        confirmLabel: "Discard",
        cancelLabel: "Keep editing",
        danger: true,
      );
      _isConfirming = false;
      if (!discard || !mounted) return;
    }
    ToxenScope.of(context).shell.setMode(InteractionMode.player);
  }

  void _copy() {
    final count = _editor?.copySelection() ?? 0;
    if (count > 0) _toast("Copied", count);
  }

  void _cut() {
    final count = _editor?.cutSelection() ?? 0;
    if (count > 0) _toast("Cut", count);
  }

  void _toast(String verb, int count) {
    Notify.log(
      "$verb $count ${count == 1 ? "cue" : "cues"}",
      expiresIn: _copyToastDuration,
    );
  }

  void _seekBy(Duration step) {
    final editor = _editor;
    if (editor == null) return;
    final target = editor.playhead + step;
    unawaited(editor.host.seek(target.isNegative ? Duration.zero : target));
  }

  void _setPlaybackRate(double rate) {
    setState(() => _playbackRate = rate);
    ToxenScope.of(context).player.playbackRate = rate;
  }

  //#endregion

  /// The key bindings, each with whether it still works while a text field
  /// has focus.
  Map<ShortcutActivator, _EditorIntent> _bindings(bool isMac) {
    final editor = _editor!;
    SingleActivator key(
      LogicalKeyboardKey trigger, {
      bool command = false,
      bool shift = false,
    }) => SingleActivator(
      trigger,
      control: command && !isMac,
      meta: command && isMac,
      shift: shift,
    );
    _EditorIntent intent(VoidCallback run, {bool inText = false}) =>
        _EditorIntent(run, worksInTextField: inText);
    return {
      key(LogicalKeyboardKey.keyS, command: true): intent(_save, inText: true),
      key(LogicalKeyboardKey.keyZ, command: true): intent(editor.undo),
      key(LogicalKeyboardKey.keyZ, command: true, shift: true): intent(
        editor.redo,
      ),
      key(LogicalKeyboardKey.keyY, command: true): intent(editor.redo),
      key(LogicalKeyboardKey.keyA, command: true): intent(editor.selectAll),
      key(LogicalKeyboardKey.keyA): intent(editor.addCueAtPlayhead),
      key(LogicalKeyboardKey.keyC, command: true): intent(_copy),
      key(LogicalKeyboardKey.keyX, command: true): intent(_cut),
      key(LogicalKeyboardKey.keyV, command: true): intent(
        editor.pasteAtPlayhead,
      ),
      key(LogicalKeyboardKey.bracketLeft): intent(() {
        final uid = editor.primarySelectedUid;
        if (uid != null) editor.setStartToPlayhead(uid);
      }),
      key(LogicalKeyboardKey.bracketRight): intent(() {
        final uid = editor.primarySelectedUid;
        if (uid != null) editor.setEndToPlayhead(uid);
      }),
      key(LogicalKeyboardKey.delete): intent(editor.removeSelectedCues),
      key(LogicalKeyboardKey.backspace): intent(editor.removeSelectedCues),
      key(LogicalKeyboardKey.arrowLeft): intent(() => _seekBy(-_seekStep)),
      key(LogicalKeyboardKey.arrowRight): intent(() => _seekBy(_seekStep)),
      key(LogicalKeyboardKey.arrowLeft, shift: true): intent(
        () => _seekBy(-_seekStepLarge),
      ),
      key(LogicalKeyboardKey.arrowRight, shift: true): intent(
        () => _seekBy(_seekStepLarge),
      ),
      key(LogicalKeyboardKey.escape): intent(() {
        if (editor.selectedUids.isNotEmpty) {
          editor.clearSelection();
        } else {
          unawaited(_exit());
        }
      }),
    };
  }

  @override
  Widget build(BuildContext context) {
    final editor = _editor;
    if (editor == null) return const SizedBox.shrink();
    final colors = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    final padding = isMobile ? ToxenMetrics.space8 : 12.0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_exit());
      },
      child: Shortcuts(
        shortcuts: _bindings(isMac),
        child: Actions(
          actions: {_EditorIntent: _EditorAction()},
          child: Focus(
            autofocus: true,
            // Swallows clicks on the empty preview space, so they don't reach
            // the background and open the panel
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: ListenableBuilder(
                listenable: editor,
                builder: (context, _) => Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? padding : ToxenMetrics.space16,
                    vertical: padding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Glass(
                        blur: 15,
                        padding: EdgeInsets.symmetric(
                          horizontal: isMobile ? 8 : ToxenMetrics.space16,
                          vertical: isMobile ? 8 : ToxenMetrics.space10,
                        ),
                        child: SubtitleEditorToolbar(
                          controller: editor,
                          songName: editor.song.displayName,
                          playbackRate: _playbackRate,
                          onPlaybackRateChanged: _setPlaybackRate,
                          onSave: _save,
                          onGenerate:
                              ToxenScope.of(context).platform.isDesktop &&
                                  _generating == null
                              ? _generate
                              : null,
                          onExit: _exit,
                          onCopy: _copy,
                          onCut: _cut,
                          onPaste: editor.pasteAtPlayhead,
                        ),
                      ),
                      SizedBox(height: padding),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final list = _CueListPanel(
                              controller: editor,
                              colors: colors,
                            );
                            if (isMobile) return list;
                            final width =
                                (constraints.maxWidth * _listMaxFraction).clamp(
                                  0.0,
                                  _listWidth,
                                );
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(width: width, child: list),
                                const Spacer(),
                              ],
                            );
                          },
                        ),
                      ),
                      if (editor.isStarted && editor.timelineVisible) ...[
                        SizedBox(height: padding),
                        SizedBox(
                          height: isMobile
                              ? _timelineHeightMobile
                              : _timelineHeight,
                          child: SubtitleTimeline(controller: editor),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The cue list in its dark glass panel.
class _CueListPanel extends StatelessWidget {
  const _CueListPanel({required this.controller, required this.colors});

  final SubtitleEditorController controller;
  final ToxenColors colors;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(ToxenMetrics.radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x66000000), Color(0x4D000000)],
            ),
            border: Border.all(color: colors.borderPrimary),
            borderRadius: BorderRadius.circular(ToxenMetrics.radius),
          ),
          child: Padding(
            padding: const EdgeInsets.all(ToxenMetrics.space10),
            child: SubtitleCueList(controller: controller),
          ),
        ),
      ),
    );
  }
}

/// A glass panel: the toolbar's gradient, accent border and blur.
class _Glass extends StatelessWidget {
  const _Glass({
    required this.blur,
    required this.padding,
    required this.child,
  });

  final double blur;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(ToxenMetrics.radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x14FFFFFF), Color(0x0AFFFFFF)],
            ),
            border: Border.all(color: colors.accentColorDim),
            borderRadius: BorderRadius.circular(ToxenMetrics.radius),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 32,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A key press that runs [run].
class _EditorIntent extends Intent {
  const _EditorIntent(this.run, {required this.worksInTextField});

  final VoidCallback run;

  /// Whether the key still acts while a text field has focus.
  final bool worksInTextField;
}

class _EditorAction extends ContextAction<_EditorIntent> {
  @override
  bool isEnabled(_EditorIntent intent, [BuildContext? context]) {
    if (intent.worksInTextField) return true;
    final focus = context ?? FocusManager.instance.primaryFocus?.context;
    return focus?.findAncestorStateOfType<EditableTextState>() == null;
  }

  @override
  Object? invoke(_EditorIntent intent, [BuildContext? context]) {
    intent.run();
    return null;
  }
}
