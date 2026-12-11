import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/import/online_media_importer.dart";
import "../../toxen/platform/media_tools.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../settings_panel/setting_actions.dart";
import "../shell/toxen_scope.dart";
import "import_playlist.dart";

/// Opens the Media Downloader (`YTD-02`, `YTD-03`): the terms the first time,
/// then the link field with its results. Toxen3's `ImportOnlineMedia`.
///
/// Only call it where `MediaTools.canDownload` or `findYtdlp` can succeed,
/// the desktop app.
Future<void> showMediaDownloader(BuildContext context) async {
  final tools = ToxenScope.of(context).platform.mediaTools;
  final importer = OnlineMediaImporter(tools: tools);
  if (!Settings.get(SettingKeys.acceptedResponsibility)) {
    final accepted = await showToxenModal<bool>(
      context,
      title: "Media Downloader - Terms & Conditions",
      size: ToxenModalSize.lg,
      builder: (context) => const _Terms(),
      footerBuilder: (context) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ToxenButton(
            label: "Cancel",
            variant: ToxenButtonVariant.outline,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(width: 8),
          ToxenButton(
            label: "I Understand",
            icon: "download",
            variant: ToxenButtonVariant.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (accepted != true || !context.mounted) return;
    Settings.set(SettingKeys.acceptedResponsibility, true);
    await commitSettings();
    if (!context.mounted) return;
  }
  await showToxenModal<void>(
    context,
    title: "Media Downloader",
    size: ToxenModalSize.lg,
    builder: (context) => _Downloader(tools: tools, importer: importer),
    footerBuilder: (context) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Close",
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

class _Terms extends StatelessWidget {
  const _Terms();

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    const points = [
      "Importing content from these providers may be illegal in your country",
      "Do not import content you do not have the rights to",
      "Do not import content that is illegal in your country",
      "Do not import content that violates platform Terms of Service",
      "Toxen is not responsible for any content you import",
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToxenAlert(
          kind: ToxenAlertKind.error,
          title: "Important Notice",
          message:
              "By using this feature, you agree that you are responsible for "
              "the content you import.",
        ),
        const SizedBox(height: 12),
        for (final point in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text("• $point", style: text.paragraph),
          ),
        const SizedBox(height: 12),
        Text(
          "This feature uses yt-dlp (github.com/yt-dlp/yt-dlp) and ffmpeg "
          "(ffmpeg.org) to download and convert media files.",
          style: text.help,
        ),
      ],
    );
  }
}

/// How far one download is.
enum _Status { ready, importing, done, error }

class _Downloader extends StatefulWidget {
  const _Downloader({required this.tools, required this.importer});

  final MediaTools tools;
  final OnlineMediaImporter importer;

  @override
  State<_Downloader> createState() => _DownloaderState();
}

class _DownloaderState extends State<_Downloader> {
  final _url = TextEditingController();
  bool _isChecking = true;
  bool _isInstalling = false;
  bool _isLoading = false;
  double? _installProgress;
  List<OnlineVideo> _videos = const [];
  List<_PlaylistEntry>? _entries;
  String _playlistTitle = "";

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    await widget.tools.findYtdlp();
    if (mounted) setState(() => _isChecking = false);
  }

  Future<void> _install() async {
    setState(() {
      _isInstalling = true;
      _installProgress = 0;
    });
    try {
      await widget.tools.installYtdlp(
        onProgress: (fraction) {
          if (mounted) setState(() => _installProgress = fraction);
        },
      );
      Notify.log("yt-dlp installed.", expiresIn: const Duration(seconds: 2));
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isInstalling = false);
    }
  }

  Future<void> _load() async {
    final url = _url.text.trim();
    if (url.isEmpty || _isLoading) return;
    setState(() {
      _isLoading = true;
      _videos = const [];
      _entries = null;
    });
    try {
      if (OnlineVideo.isPlaylistUrl(url)) {
        final videos = await widget.tools.fetchPlaylist(url);
        if (!mounted) return;
        if (videos.isEmpty) {
          Notify.error("No videos found in playlist");
        } else {
          final known = {
            for (final song in SongLibrary.songs)
              if (song.url != null) song.url,
          };
          setState(() {
            _playlistTitle = videos.first.playlistTitle ?? "YouTube Playlist";
            _entries = [
              for (final video in videos)
                _PlaylistEntry(
                  video,
                  isSelected: !known.contains(video.originalUrl),
                ),
            ];
          });
        }
      } else {
        final videos = await widget.tools.fetchVideoInfo(url);
        if (!mounted) return;
        if (videos.isEmpty) Notify.error("No media found at that link.");
        setState(() => _videos = videos);
      }
    } on ToxenException catch (error) {
      Notify.error("Failed to load video information: ${error.message}");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    if (_isChecking) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!widget.tools.canDownload) return _buildMissing(text);
    final entries = _entries;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToxenAlert(
          kind: ToxenAlertKind.warning,
          title: "Usage Guidelines",
          message:
              "Please ensure you have the right to download and use this "
              "content. Respect copyright laws and platform terms of service.",
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: ToxenTextInput(
                controller: _url,
                hint: "https://youtube.com/watch?v=... or https://soundcloud.com/...",
                leadingIcon: "external-link",
                enabled: !_isLoading,
                onSubmitted: (_) => unawaited(_load()),
              ),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: _isLoading ? "Loading..." : "Load",
              icon: "download",
              variant: ToxenButtonVariant.filled,
              onPressed: _isLoading ? null : () => unawaited(_load()),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoading) const LinearProgressIndicator(),
        if (entries != null)
          _PlaylistView(
            entries: entries,
            title: _playlistTitle,
            importer: widget.importer,
          )
        else
          for (final video in _videos)
            _VideoCard(
              key: ValueKey(video.originalUrl),
              video: video,
              importer: widget.importer,
            ),
        const SizedBox(height: 4),
        Text(
          "Songs are downloaded as MP3. Toxen needs ffmpeg to convert them.",
          style: text.help,
        ),
      ],
    );
  }

  Widget _buildMissing(ToxenTextStyles text) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToxenAlert(
          kind: ToxenAlertKind.warning,
          title: "yt-dlp isn't installed",
          message:
              "The Media Downloader needs yt-dlp. Toxen can download it into "
              "its own folder, or install it with your package manager "
              "(`sudo pacman -S yt-dlp` on Arch, `sudo apt install yt-dlp` on "
              "Debian or Ubuntu) and reopen this window.",
        ),
        const SizedBox(height: 12),
        if (_isInstalling)
          LinearProgressIndicator(value: _installProgress)
        else
          Align(
            alignment: Alignment.centerLeft,
            child: ToxenButton(
              label: "Install yt-dlp",
              icon: "download",
              variant: ToxenButtonVariant.filled,
              onPressed: () async {
                await _install();
                if (mounted) setState(() {});
              },
            ),
          ),
      ],
    );
  }
}

/// A video that can be imported with its own button, subtitle choice and
/// progress (Toxen3 `VideoCard`).
class _VideoCard extends StatefulWidget {
  const _VideoCard({super.key, required this.video, required this.importer});

  final OnlineVideo video;
  final OnlineMediaImporter importer;

  @override
  State<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<_VideoCard> {
  static const _noSubtitles = "";

  String _subtitle = _noSubtitles;
  _Status _status = _Status.ready;
  double _progress = 0;
  ToolCancelToken? _cancel;

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _import() async {
    final cancel = ToolCancelToken();
    setState(() {
      _cancel = cancel;
      _status = _Status.importing;
      _progress = 0;
    });
    try {
      final song = await widget.importer.importVideo(
        widget.video,
        subtitleLanguage: _subtitle == _noSubtitles ? null : _subtitle,
        onProgress: (fraction) {
          if (mounted) setState(() => _progress = fraction);
        },
        cancel: cancel,
      );
      if (mounted) setState(() => _status = _Status.done);
      final target = importTargetPlaylist();
      final isAdded = target != null && await addImportedSongs(target, [song]);
      Notify.log(
        isAdded
            ? addedToPlaylistMessage(1, target)
            : "Imported ${widget.video.title}",
        expiresIn: const Duration(seconds: 3),
      );
    } on MediaToolsCancelled {
      if (mounted) setState(() => _status = _Status.ready);
    } on ToxenException catch (error) {
      Notify.error(error.message);
      if (mounted) setState(() => _status = _Status.error);
    } finally {
      _cancel = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final colors = context.toxenColors;
    final video = widget.video;
    final languages = video.subtitleLanguages;
    final isBusy = _status == _Status.importing;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.borderPrimary),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumbnail(url: video.thumbnail, width: 128, height: 72),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      style: text.h3,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text("by ${video.uploader}", style: text.help),
                    const SizedBox(height: 4),
                    Text(_statusLabel, style: text.help),
                  ],
                ),
              ),
            ],
          ),
          if (languages.isNotEmpty) ...[
            const SizedBox(height: 8),
            ToxenSelect<String>(
              label: "Subtitles (${languages.length} available)",
              value: _subtitle,
              enabled: !isBusy && _status != _Status.done,
              options: [
                const ToxenSelectOption(value: _noSubtitles, label: "None"),
                for (final language in languages)
                  ToxenSelectOption(
                    value: language.code,
                    label: language.label,
                  ),
              ],
              onChanged: (value) => setState(() => _subtitle = value),
            ),
          ],
          const SizedBox(height: 8),
          if (isBusy) ...[
            LinearProgressIndicator(value: _progress > 0 ? _progress : null),
            const SizedBox(height: 8),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isBusy)
                ToxenButton(label: "Cancel", onPressed: () => _cancel?.cancel())
              else
                ToxenButton(
                  label: _status == _Status.done ? "Imported" : "Import",
                  icon: "music",
                  variant: ToxenButtonVariant.light,
                  onPressed: _status == _Status.done || SongLibrary.isReadOnly
                      ? null
                      : () => unawaited(_import()),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String get _statusLabel => switch (_status) {
    _Status.ready => "Ready",
    _Status.importing => "Importing ${(_progress * 100).round()}%",
    _Status.done => "Imported",
    _Status.error => "Error",
  };
}

/// One row of a playlist import (Toxen3 `PlaylistVideoEntry`).
class _PlaylistEntry {
  _PlaylistEntry(this.video, {required this.isSelected})
    : title = OnlineMediaImporter.suggestInfo(video).title,
      artist = OnlineMediaImporter.suggestInfo(video).artist;

  final OnlineVideo video;
  bool isSelected;
  String title;
  String artist;
  _Status status = _Status.ready;
}

class _PlaylistView extends StatefulWidget {
  const _PlaylistView({
    required this.entries,
    required this.title,
    required this.importer,
  });

  final List<_PlaylistEntry> entries;
  final String title;
  final OnlineMediaImporter importer;

  @override
  State<_PlaylistView> createState() => _PlaylistViewState();
}

class _PlaylistViewState extends State<_PlaylistView> {
  // Starts with the playlist chosen in the Import section
  final _target = TextEditingController(
    text: importTargetPlaylist()?.name ?? "",
  );
  bool _isImporting = false;
  ToolCancelToken? _cancel;

  @override
  void dispose() {
    _cancel?.cancel();
    _target.dispose();
    super.dispose();
  }

  Iterable<_PlaylistEntry> get _pending => widget.entries.where(
    (entry) => entry.isSelected && entry.status != _Status.done,
  );

  void _selectAll(bool value) => setState(() {
    for (final entry in widget.entries) {
      if (entry.status != _Status.done) entry.isSelected = value;
    }
  });

  Future<void> _import() async {
    final queue = _pending.toList();
    if (queue.isEmpty) return;
    final cancel = ToolCancelToken();
    setState(() {
      _isImporting = true;
      _cancel = cancel;
    });
    final imported = <Song>[];
    var index = 0;
    final notice = Notify.notify(
      title: "Importing ${queue.length} song${queue.length == 1 ? "" : "s"}",
      message: "0 / ${queue.length}",
      expiresIn: null,
      disableClose: true,
    );
    try {
      for (final entry in queue) {
        if (cancel.isCancelled) break;
        index++;
        if (mounted) setState(() => entry.status = _Status.importing);
        try {
          final song = await widget.importer.importVideo(
            entry.video,
            title: entry.title,
            artist: entry.artist,
            cancel: cancel,
          );
          imported.add(song);
          entry.status = _Status.done;
        } on MediaToolsCancelled {
          entry.status = _Status.ready;
        } on ToxenException {
          entry.status = _Status.error;
        }
        if (mounted) setState(() {});
        if (index < queue.length) {
          notice.update(message: "${index + 1} / ${queue.length}");
        }
      }
      await _addToPlaylist(imported);
    } finally {
      notice.close();
      _cancel = null;
      if (mounted) setState(() => _isImporting = false);
    }
    Notify.log(
      "Imported ${imported.length} of ${queue.length} songs",
      expiresIn: const Duration(seconds: 4),
    );
  }

  Future<void> _addToPlaylist(List<Song> songs) async {
    final name = _target.text.trim();
    if (name.isEmpty || songs.isEmpty) return;
    try {
      final playlist =
          Playlists.all
              .where((playlist) => playlist.name == name)
              .firstOrNull ??
          await Playlists.create(name);
      await Playlists.addSongs(playlist, songs);
    } on ToxenException catch (error) {
      Notify.error("Failed to add the songs to $name: ${error.message}");
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final selected = _pending.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: text.h3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text("${widget.entries.length} videos", style: text.help),
          ],
        ),
        const SizedBox(height: 8),
        ToxenTextInput(
          controller: _target,
          label: "Add to Toxen Playlist (optional)",
          hint: "Type a playlist name...",
          enabled: !_isImporting,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            ToxenButton(
              label: "Select All",
              compact: true,
              onPressed: _isImporting ? null : () => _selectAll(true),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: "Deselect All",
              compact: true,
              onPressed: _isImporting ? null : () => _selectAll(false),
            ),
            const Spacer(),
            Text("$selected selected", style: text.help),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final entry in widget.entries)
                _PlaylistRow(
                  key: ObjectKey(entry),
                  entry: entry,
                  enabled: !_isImporting,
                  onChanged: () => setState(() {}),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (_isImporting)
              ToxenButton(label: "Cancel", onPressed: () => _cancel?.cancel())
            else
              ToxenButton(
                label: "Import $selected selected",
                icon: "download",
                variant: ToxenButtonVariant.filled,
                onPressed: selected == 0 || SongLibrary.isReadOnly
                    ? null
                    : () => unawaited(_import()),
              ),
          ],
        ),
      ],
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    super.key,
    required this.entry,
    required this.enabled,
    required this.onChanged,
  });

  final _PlaylistEntry entry;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final isEditable = enabled && entry.status != _Status.done;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: ToxenCheckbox(
              value: entry.isSelected,
              label: "",
              enabled: isEditable,
              onChanged: (value) {
                entry.isSelected = value;
                onChanged();
              },
            ),
          ),
          _Thumbnail(url: entry.video.thumbnail, width: 64, height: 36),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: ToxenTextInput(
              initialValue: entry.title,
              hint: "Title",
              enabled: isEditable,
              onChanged: (value) => entry.title = value,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ToxenTextInput(
              initialValue: entry.artist,
              hint: "Artist",
              enabled: isEditable,
              onChanged: (value) => entry.artist = value,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            child: Text(switch (entry.status) {
              _Status.ready => "Pending",
              _Status.importing => "Importing",
              _Status.done => "Done",
              _Status.error => "Error",
            }, style: text.help),
          ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.url,
    required this.width,
    required this.height,
  });

  final String url;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final placeholder = Container(
      width: width,
      height: height,
      color: colors.surfaceBgActive,
    );
    if (url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => placeholder,
      ),
    );
  }
}
