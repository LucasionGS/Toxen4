import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";

/// The Subtitles section for the playing song: file, offset and the button
/// that opens the subtitle editor (Toxen3 `SubtitleEditorPanel.tsx`; SUB-09,
/// ED-14).
///
/// Reads services with `ToxenScope.of(context)`.
class SubtitlePanel extends StatelessWidget {
  /// Creates the widget.
  const SubtitlePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final player = ToxenScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.current;
        // Scrolls with the panel's controller, so a short screen (a phone in
        // landscape) can still reach the offset field
        return CustomScrollView(
          slivers: [
            SliverSectionHeader(
              title: "Subtitles",
              animate: !Settings.get(SettingKeys.lowPerformanceMode),
            ),
            SliverPadding(
              padding: SidepanelSection.paddingOf(context),
              sliver: SliverToBoxAdapter(
                child: song == null
                    ? const ToxenAlert(
                        kind: ToxenAlertKind.warning,
                        icon: "file-text",
                        message:
                            "No song is currently playing. Play a song to "
                            "edit its subtitles.",
                      )
                    : _SongSubtitles(key: ValueKey(song.uid), song: song),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What the panel shows for one song: current file, editor button and offset.
class _SongSubtitles extends StatefulWidget {
  const _SongSubtitles({super.key, required this.song});

  final Song song;

  @override
  State<_SongSubtitles> createState() => _SongSubtitlesState();
}

class _SongSubtitlesState extends State<_SongSubtitles> {
  /// How much one press of the arrows changes the offset, ms.
  static const _step = 50;

  late final TextEditingController _text;
  final _focus = FocusNode();
  bool _isDirty = false;

  Song get _song => widget.song;

  int get _delayMs => _song.settings.subtitleDelay?.inMilliseconds ?? 0;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: "$_delayMs");
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _text.dispose();
    _save();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) _save();
  }

  void _setDelay(int milliseconds) {
    _song.settings.subtitleDelay = milliseconds == 0
        ? null
        : Duration(milliseconds: milliseconds);
    _isDirty = true;
  }

  void _onChanged(String value) {
    if (value.isEmpty || value == "-") return _setDelay(0);
    final parsed = int.tryParse(value);
    if (parsed != null) _setDelay(parsed);
  }

  void _stepBy(int amount) {
    _setDelay(_delayMs + amount);
    _text.text = "$_delayMs";
    _save();
  }

  Future<void> _save() async {
    if (!_isDirty) return;
    _isDirty = false;
    try {
      await SongLibrary.saveSong(_song);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  void _openEditor() {
    final shell = ToxenScope.of(context).shell;
    if (SongLibrary.isReadOnly) {
      Notify.error(
        "The library is read-only until the Toxen3 import is applied or "
        "skipped, so subtitles can't be saved yet.",
      );
      return;
    }
    shell.setMode(InteractionMode.subtitlesEditor);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final file = _song.paths.subtitles;
    final isReadOnly = SongLibrary.isReadOnly;
    final dimmed = text.hint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text("Current song: ${_song.displayName}", style: dimmed),
        const SizedBox(height: ToxenMetrics.space10),
        if (file == null)
          const ToxenAlert(
            icon: "file-text",
            message:
                "This song has no subtitles yet. The editor will create a new "
                ".tst file.",
          )
        else
          Row(
            children: [
              ToxenBadge(_extensionOf(file)),
              const SizedBox(width: ToxenMetrics.space8),
              Expanded(
                child: Text(
                  file,
                  style: text.input,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        const SizedBox(height: ToxenMetrics.space10),
        ToxenButton(
          label: "Open Subtitle Editor",
          icon: "edit",
          variant: ToxenButtonVariant.filled,
          expand: true,
          onPressed: _openEditor,
        ),
        if (file != null) ...[
          const SizedBox(height: ToxenMetrics.space10),
          ToxenTextInput(
            controller: _text,
            focusNode: _focus,
            label: "Subtitle Offset (ms)",
            description:
                "Delays the subtitles relative to the music. Negative shows "
                "them earlier.",
            leadingIcon: "clock",
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp("[-0-9]")),
            ],
            enabled: !isReadOnly,
            onChanged: _onChanged,
            onSubmitted: (_) => _save(),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToxenIconButton(
                  icon: "chevron-down",
                  size: 22,
                  iconSize: 14,
                  subtle: true,
                  tooltip: "Earlier by $_step ms",
                  onPressed: isReadOnly ? null : () => _stepBy(-_step),
                ),
                ToxenIconButton(
                  icon: "chevron-up",
                  size: 22,
                  iconSize: 14,
                  subtle: true,
                  tooltip: "Later by $_step ms",
                  onPressed: isReadOnly ? null : () => _stepBy(_step),
                ),
              ],
            ),
          ),
          if (isReadOnly) ...[
            const SizedBox(height: ToxenMetrics.space8),
            Text(
              "The library is read-only, so the offset can't be changed.",
              style: text.help,
            ),
          ],
        ],
        const SizedBox(height: ToxenMetrics.space16),
        Text(
          "Supports SRT, VTT, TST (Toxen Subtitles), and LRC files. The TST "
          "format also stores styling like colors, fonts, and positioning.",
          style: text.help,
        ),
      ],
    );
  }

  String _extensionOf(String path) {
    final dot = path.lastIndexOf(".");
    return dot < 0 ? "" : path.substring(dot + 1);
  }
}
