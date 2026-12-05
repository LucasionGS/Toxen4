import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_draft.dart";
import "subtitle_cue_row.dart";
import "subtitle_editor_controller.dart";
import "subtitle_style_row.dart";

/// The scrolling list of cues and style changes, ordered by time, with the
/// cue count and the follow-playback switch (Toxen3 `SubtitleCueList.tsx`;
/// `SUB-11`).
///
/// While the song plays and "Follow playback" is on, it scrolls to the cue
/// playing, unless the user is typing in a row. The selected cue is
/// scrolled into view when it changes.
class SubtitleCueList extends StatefulWidget {
  /// Creates the list for [controller].
  const SubtitleCueList({super.key, required this.controller});

  /// The editor.
  final SubtitleEditorController controller;

  @override
  State<SubtitleCueList> createState() => _SubtitleCueListState();
}

class _SubtitleCueListState extends State<SubtitleCueList> {
  /// Height guessed for rows that were never built, to scroll near them.
  static const _estimatedRowHeight = 112.0;
  static const _revealAlignment = 0.3;
  static const _followDuration = Duration(milliseconds: 250);

  final _scroll = ScrollController();
  final _viewportKey = GlobalKey();
  final _rowKeys = <int, GlobalKey>{};
  int? _activeUid;
  int? _revealedUid;

  SubtitleEditorController get _editor => widget.controller;

  @override
  void initState() {
    super.initState();
    _editor.host.positionChanges.addListener(_onPosition);
    _editor.addListener(_onEdited);
    _activeUid = _editor.cueAt(_editor.host.position)?.uid;
  }

  @override
  void dispose() {
    _editor.host.positionChanges.removeListener(_onPosition);
    _editor.removeListener(_onEdited);
    _scroll.dispose();
    super.dispose();
  }

  void _onPosition() {
    final uid = _editor.cueAt(_editor.host.position)?.uid;
    if (uid == _activeUid) return;
    setState(() => _activeUid = uid);
    if (uid == null || !_editor.followPlayback || !_editor.host.isPlaying) {
      return;
    }
    if (FocusManager.instance.primaryFocus?.context
            ?.findAncestorStateOfType<EditableTextState>() !=
        null) {
      return;
    }
    _reveal(uid, animate: true);
  }

  void _onEdited() {
    // Cues arrive after the list mounts, and edits move the playing cue
    final active = _editor.cueAt(_editor.host.position)?.uid;
    if (active != _activeUid) setState(() => _activeUid = active);
    final uid = _editor.primarySelectedUid;
    if (uid == _revealedUid) return;
    _revealedUid = uid;
    if (uid != null) _reveal(uid, animate: false);
  }

  /// Scrolls to the row of [uid] when it isn't fully in view.
  void _reveal(int uid, {required bool animate}) {
    final context = _rowKeys[uid]?.currentContext;
    if (context == null) {
      _jumpNear(uid);
      return;
    }
    final row = context.findRenderObject();
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (row is! RenderBox || viewport is! RenderBox || !row.attached) return;
    final top = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
    if (top >= 0 && top + row.size.height <= viewport.size.height) return;
    Scrollable.ensureVisible(
      context,
      alignment: _revealAlignment,
      duration: animate ? _followDuration : Duration.zero,
    );
  }

  /// Moves the list to where the unbuilt row of [uid] should be, then
  /// scrolls to the row itself once it exists.
  void _jumpNear(int uid) {
    final index = _entries().indexWhere((entry) => entry.uid == uid);
    if (index < 0 || !_scroll.hasClients) return;
    final target = (index * _estimatedRowHeight).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _rowKeys[uid]?.currentContext == null) return;
      _reveal(uid, animate: false);
    });
  }

  List<_Entry> _entries() {
    final entries = [
      for (final cue in _editor.cues) _Entry.cue(cue),
      for (final event in _editor.styleEvents) _Entry.style(event),
    ];
    // A style change shows before the cue starting at the same time
    entries.sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      if (byTime != 0) return byTime;
      return a.isStyle == b.isStyle ? 0 : (a.isStyle ? -1 : 1);
    });
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _editor,
      builder: (context, _) {
        final entries = _entries();
        _rowKeys.removeWhere(
          (uid, _) => !entries.any((entry) => entry.uid == uid),
        );
        final overlapping = _editor.overlappingUids;
        final count = _editor.cues.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              count: count,
              followPlayback: _editor.followPlayback,
              onFollowChanged: _editor.setFollowPlayback,
            ),
            Expanded(
              child: entries.isEmpty
                  ? _Empty(onAdd: _editor.addCueAtPlayhead)
                  : ListView.separated(
                      key: _viewportKey,
                      controller: _scroll,
                      padding: const EdgeInsets.only(top: ToxenMetrics.space8),
                      itemCount: entries.length,
                      separatorBuilder: (context, _) =>
                          const SizedBox(height: ToxenMetrics.space8),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        final key = _rowKeys.putIfAbsent(
                          entry.uid,
                          GlobalKey.new,
                        );
                        final cue = entry.cue;
                        final event = entry.event;
                        return KeyedSubtree(
                          key: key,
                          child: cue != null
                              ? SubtitleCueRow(
                                  key: ValueKey("cue-${cue.uid}"),
                                  controller: _editor,
                                  cue: cue,
                                  isActive: cue.uid == _activeUid,
                                  isSelected: _editor.isSelected(cue.uid),
                                  isOverlapping: overlapping.contains(cue.uid),
                                )
                              : SubtitleStyleRow(
                                  key: ValueKey("style-${event!.uid}"),
                                  controller: _editor,
                                  event: event,
                                ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// A cue or a style change, for ordering them together.
class _Entry {
  _Entry.cue(DraftCue this.cue) : event = null;
  _Entry.style(DraftStyleEvent this.event) : cue = null;

  final DraftCue? cue;
  final DraftStyleEvent? event;

  bool get isStyle => event != null;
  int get uid => cue?.uid ?? event!.uid;
  Duration get time => cue?.start ?? event!.time;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.count,
    required this.followPlayback,
    required this.onFollowChanged,
  });

  final int count;
  final bool followPlayback;
  final ValueChanged<bool> onFollowChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Container(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, ToxenMetrics.space4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.borderSecondary)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "$count ${count == 1 ? "cue" : "cues"}",
            style: TextStyle(color: colors.textSecondary, fontSize: 12),
          ),
          ToxenCheckbox(
            label: "Follow playback",
            value: followPlayback,
            onChanged: onFollowChanged,
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: context.toxenColors.textMuted);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("No subtitles yet.", style: style),
          const SizedBox(height: ToxenMetrics.space8),
          Text(
            "Seek to where the first line starts and add a cue.",
            style: style,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: ToxenMetrics.space8),
          ToxenButton(
            label: "Add first cue",
            icon: "plus",
            variant: ToxenButtonVariant.filled,
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}
