import "dart:async";

import "package:flutter/services.dart";
import "package:http/http.dart" as http;
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/integrations/lyrics/lrclib_client.dart";
import "../../toxen/integrations/lyrics/lyrics_files.dart";
import "../../toxen/integrations/lyrics/lyrics_match.dart";
import "../../toxen/integrations/lyrics/lyrics_naming.dart";
import "../../toxen/subtitles/lrc_parser.dart";
import "../../toxen/toxen_exception.dart";
import "../about/app_version.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "edit_song_session.dart";
import "lyrics_match_row.dart";

/// Opens the online lyrics finder for the song of [session]: searches
/// LRCLIB by artist and title, previews the matches and saves a synced one
/// as the song's subtitles.
///
/// [client] replaces the LRCLIB client, for screens that must not use the
/// network; the caller then owns it.
Future<void> showLyricsFinder(
  BuildContext context, {
  required EditSongSession session,
  LrclibClient? client,
}) {
  final services = ToxenScope.of(context);
  return showToxenModal<void>(
    context,
    title: "Find lyrics online",
    size: ToxenModalSize.lg,
    builder: (context) =>
        _LyricsFinder(session: session, services: services, client: client),
  );
}

class _LyricsFinder extends StatefulWidget {
  const _LyricsFinder({
    required this.session,
    required this.services,
    required this.client,
  });

  final EditSongSession session;
  final ToxenServices services;
  final LrclibClient? client;

  @override
  State<_LyricsFinder> createState() => _LyricsFinderState();
}

enum _Phase { idle, loading, done, failed }

class _LyricsFinderState extends State<_LyricsFinder> {
  static const _listHeight = 232.0;
  static const _desktopListHeight = 256.0;
  static const _previewHeight = 148.0;

  late final TextEditingController _title;
  late final TextEditingController _artist;
  http.Client? _http;
  late final LrclibClient _client;
  _Phase _phase = _Phase.idle;
  String _error = "";
  List<LyricsMatch> _matches = const [];
  LyricsMatch? _selected;
  bool _isSaving = false;
  int _searchToken = 0;

  Duration? get _songDuration => widget.session.song.duration;

  @override
  void initState() {
    super.initState();
    final song = widget.session.song;
    final artist =
        song.artist ?? (song.coArtists.isEmpty ? "" : song.coArtists.first);
    _artist = TextEditingController(text: LyricsNaming.cleanArtist(artist));
    _title = TextEditingController(
      text: LyricsNaming.cleanTitle(song.title ?? "", artist: artist),
    );
    final injected = widget.client;
    if (injected == null) {
      final connection = _http = http.Client();
      _client = LrclibClient(connection, userAgent: "Toxen4/$appVersion");
    } else {
      _client = injected;
    }
    if (_title.text.trim().isNotEmpty) unawaited(_search());
  }

  @override
  void dispose() {
    _searchToken++;
    _title.dispose();
    _artist.dispose();
    _http?.close();
    super.dispose();
  }

  Future<void> _search() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final token = ++_searchToken;
    setState(() {
      _phase = _Phase.loading;
      _selected = null;
    });
    try {
      final song = widget.session.song;
      final matches = await _client.find(
        title: title,
        artist: _artist.text,
        album: song.album,
        duration: _songDuration,
      );
      if (!mounted || token != _searchToken) return;
      setState(() {
        _matches = matches;
        _selected = matches.isEmpty ? null : matches.first;
        _phase = _Phase.done;
      });
    } on ToxenException catch (error) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _error = error.message;
        _phase = _Phase.failed;
      });
    }
  }

  Future<void> _use(LyricsMatch match) async {
    final lrc = match.syncedLyrics;
    if (lrc == null || _isSaving) return;
    final services = widget.services;
    final song = widget.session.song;
    setState(() => _isSaving = true);
    try {
      parseLrc(lrc);
      final name = await LyricsFiles.save(song, lrc);
      widget.session.setPath("subtitles", name);
      if (identical(services.player.current, song)) {
        await services.subtitles.reload();
      }
      Notify.log(
        "Saved the lyrics as $name and set them as the subtitles.",
        expiresIn: const Duration(seconds: 3),
      );
      if (mounted) Navigator.of(context).pop();
    } on ToxenException catch (error) {
      Notify.error("Couldn't use these lyrics: ${error.message}");
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _copy(String lyrics) async {
    await Clipboard.setData(ClipboardData(text: lyrics));
    Notify.log("Copied the lyrics.", expiresIn: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final selected = _selected;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _buildSearchBar(isMobile),
        SizedBox(
          height: isMobile ? _listHeight : _desktopListHeight,
          child: _buildResults(),
        ),
        if (selected != null) ..._buildPreview(selected, isMobile),
      ],
    );
  }

  Widget _buildSearchBar(bool isMobile) {
    final title = ToxenTextInput(
      controller: _title,
      label: "Title",
      leadingIcon: "music",
      autofocus: _title.text.trim().isEmpty,
      onSubmitted: (_) => unawaited(_search()),
    );
    final artist = ToxenTextInput(
      controller: _artist,
      label: "Artist",
      leadingIcon: "microphone",
      onSubmitted: (_) => unawaited(_search()),
    );
    final button = ToxenButton(
      label: "Search",
      icon: "search",
      variant: ToxenButtonVariant.filled,
      expand: isMobile,
      onPressed: _phase == _Phase.loading ? null : () => unawaited(_search()),
    );
    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [title, artist, button],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 8,
      children: [
        Expanded(flex: 5, child: title),
        Expanded(flex: 4, child: artist),
        button,
      ],
    );
  }

  Widget _buildResults() {
    switch (_phase) {
      case _Phase.idle:
        return const ToxenEmptyState(
          icon: "search",
          title: "Search for lyrics",
          message: "Enter a title and press Enter or Search.",
        );
      case _Phase.loading:
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      case _Phase.failed:
        return ToxenEmptyState(
          icon: "alert-circle",
          title: "The lookup failed",
          message: _error,
          actionLabel: "Try again",
          actionIcon: "search",
          onAction: () => unawaited(_search()),
        );
      case _Phase.done:
        if (_matches.isEmpty) {
          return const ToxenEmptyState(
            icon: "search",
            title: "No lyrics found",
            message: "Try fewer words in the title, or leave the artist empty.",
          );
        }
        return ListView.separated(
          itemCount: _matches.length,
          separatorBuilder: (context, index) => const SizedBox(height: 6),
          itemBuilder: (context, index) {
            final match = _matches[index];
            return LyricsMatchRow(
              key: ValueKey(match.id),
              match: match,
              songDuration: _songDuration,
              isSelected: identical(match, _selected),
              onTap: () => setState(() => _selected = match),
            );
          },
        );
    }
  }

  List<Widget> _buildPreview(LyricsMatch match, bool isMobile) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final lyrics = match.syncedLyrics ?? match.plainLyrics;
    final note = match.hasSynced
        ? null
        : match.isPlainOnly
        ? "Plain lyrics have no timing, so they can't be used as subtitles. "
              "You can copy them."
        : "This track has no lyrics to use.";
    final copy = ToxenButton(
      label: "Copy lyrics",
      icon: "copy",
      variant: ToxenButtonVariant.outline,
      expand: isMobile,
      onPressed: lyrics == null ? null : () => unawaited(_copy(lyrics)),
    );
    final use = ToxenButton(
      label: _isSaving ? "Saving..." : "Use these lyrics",
      icon: "check",
      variant: ToxenButtonVariant.filled,
      expand: isMobile,
      onPressed: match.hasSynced && !_isSaving
          ? () => unawaited(_use(match))
          : null,
    );
    return [
      Container(
        height: _previewHeight,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.primaryBg.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          border: Border.all(color: colors.borderPrimary),
        ),
        child: lyrics == null
            ? Center(child: Text("No lyrics to preview.", style: text.help))
            : SingleChildScrollView(
                child: SelectableText(
                  lyrics,
                  style: text.paragraph.copyWith(fontSize: 13, height: 1.5),
                ),
              ),
      ),
      if (note != null) Text(note, style: text.help),
      if (isMobile)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [use, copy],
        )
      else
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 8,
          children: [copy, use],
        ),
    ];
  }
}
