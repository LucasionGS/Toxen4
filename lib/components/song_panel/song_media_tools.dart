import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/media_batch_converter.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/platform/media_tools.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";

/// The song's media file in its folder, its name, and where a copy named
/// [outputName] would go, or `null` with an error shown when the song has no
/// local media file.
({String input, String media, String? Function(String name) output})? _locate(
  Song song,
) {
  final storage = song.storage;
  final media = song.paths.media;
  final input = media == null ? null : storage?.fileLocation(song, media);
  if (storage == null || media == null || input == null) {
    Notify.error("The song has no local media file.");
    return null;
  }
  return (
    input: input,
    media: media,
    output: (name) {
      final slash = media.lastIndexOf("/");
      final folder = slash < 0 ? "" : media.substring(0, slash + 1);
      return "$folder$name";
    },
  );
}

/// Makes [relative] (a song-relative path) the song's media and, when it is
/// the song playing, plays it again so the new file is heard.
Future<void> _useMedia(BuildContext context, Song song, String relative) =>
    _useMediaWith(ToxenScope.of(context).player, song, relative);

Future<void> _useMediaWith(
  MusicPlayerController player,
  Song song,
  String relative,
) async {
  song.paths.media = relative;
  await SongLibrary.saveSong(song);
  if (player.current == song) await player.playSong(song);
}

/// Opens the trim dialog for [song] (`LIB-19`, `YTD-09`): pick the start and
/// end, and the part in between becomes `trimmed.<file>`, the song's new
/// media. Toxen3 used the playing song's length (`B-05`); this reads the
/// length of the song being trimmed.
Future<void> showTrimSongDialog(BuildContext context, Song song) async {
  final tools = ToxenScope.of(context).platform.mediaTools;
  final location = _locate(song);
  if (location == null) return;
  final length = await tools.probeDuration(location.input);
  if (!context.mounted) return;
  if (length == null || length <= Duration.zero) {
    Notify.error(
      "Could not read the length of ${song.displayName}. Check that ffmpeg "
      "is installed and the file plays.",
    );
    return;
  }
  final actions = _TrimActions();
  await showToxenModal<void>(
    context,
    title: "Trimming ${song.displayName}",
    builder: (modalContext) => _TrimBody(
      song: song,
      length: length,
      tools: tools,
      location: location,
      actions: actions,
      useMedia: (relative) => _useMedia(context, song, relative),
    ),
    footerBuilder: (modalContext) => ListenableBuilder(
      listenable: actions,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ToxenButton(
            label: "Cancel",
            variant: ToxenButtonVariant.outline,
            onPressed: actions.isTrimming
                ? actions.cancel
                : () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          ToxenButton(
            label: actions.isTrimming ? "Trimming..." : "Trim",
            icon: "cut",
            variant: ToxenButtonVariant.filled,
            onPressed: actions.canTrim ? actions.trim : null,
          ),
        ],
      ),
    ),
  );
  actions.dispose();
}

/// What the trim dialog's footer shows and starts; [_TrimBody] fills it in.
class _TrimActions extends ChangeNotifier {
  bool _canTrim = false;
  bool _isTrimming = false;
  bool _isDisposed = false;
  Future<void> Function()? _trim;
  VoidCallback? _cancel;

  /// Whether the chosen range is long enough to trim.
  bool get canTrim => _canTrim && !_isTrimming;

  /// Whether ffmpeg is cutting the song.
  bool get isTrimming => _isTrimming;

  /// Starts the trim.
  Future<void> trim() async => await _trim?.call();

  /// Stops the running trim.
  void cancel() => _cancel?.call();

  // Called while the body builds, so listeners are told after the frame
  void _sync({required bool canTrim, required bool isTrimming}) {
    if (canTrim == _canTrim && isTrimming == _isTrimming) return;
    _canTrim = canTrim;
    _isTrimming = isTrimming;
    scheduleMicrotask(() {
      if (!_isDisposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

class _TrimBody extends StatefulWidget {
  const _TrimBody({
    required this.song,
    required this.length,
    required this.tools,
    required this.location,
    required this.actions,
    required this.useMedia,
  });

  final Song song;
  final Duration length;
  final MediaTools tools;
  final ({String input, String media, String? Function(String) output})
  location;
  final _TrimActions actions;
  final Future<void> Function(String relative) useMedia;

  @override
  State<_TrimBody> createState() => _TrimBodyState();
}

class _TrimBodyState extends State<_TrimBody> {
  late RangeValues _range = RangeValues(
    0,
    widget.length.inMilliseconds.toDouble(),
  );
  bool _showMilliseconds = false;
  bool _isTrimming = false;
  double _progress = 0;
  ToolCancelToken? _cancel;

  @override
  void initState() {
    super.initState();
    widget.actions
      .._trim = _trim
      .._cancel = () => _cancel?.cancel();
  }

  @override
  void dispose() {
    widget.actions
      .._trim = null
      .._cancel = null;
    _cancel?.cancel();
    super.dispose();
  }

  String _format(double milliseconds) {
    final value = Duration(milliseconds: milliseconds.round());
    String two(int number) => number.toString().padLeft(2, "0");
    final hours = value.inHours > 0 ? "${value.inHours}:" : "";
    final fraction = _showMilliseconds
        ? ".${(value.inMilliseconds % 1000).toString().padLeft(3, "0")}"
        : "";
    return "$hours${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}"
        "$fraction";
  }

  Future<void> _trim() async {
    final media = widget.location.media;
    final name = media.substring(media.lastIndexOf("/") + 1);
    final relative = widget.location.output("trimmed.$name");
    final output = relative == null
        ? null
        : widget.song.storage?.fileLocation(widget.song, relative);
    if (relative == null || output == null) {
      Notify.error("The song's folder isn't on disk.");
      return;
    }
    final cancel = ToolCancelToken();
    setState(() {
      _isTrimming = true;
      _cancel = cancel;
      _progress = 0;
    });
    try {
      await widget.tools.trim(
        widget.location.input,
        output,
        start: Duration(milliseconds: _range.start.round()),
        end: Duration(milliseconds: _range.end.round()),
        onProgress: (fraction) {
          if (mounted) setState(() => _progress = fraction);
        },
        cancel: cancel,
      );
      await widget.useMedia(relative);
      Notify.log(
        "Trimmed song: ${widget.song.displayName}",
        expiresIn: const Duration(seconds: 2),
      );
      if (mounted) Navigator.of(context).pop();
    } on MediaToolsCancelled {
      // The user stopped it.
    } on ToxenException catch (error) {
      Notify.error("Something went wrong trimming the song: ${error.message}");
    } finally {
      _cancel = null;
      if (mounted) setState(() => _isTrimming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final max = widget.length.inMilliseconds.toDouble();
    widget.actions._sync(
      canTrim: _range.end - _range.start >= 1,
      isTrimming: _isTrimming,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "Pick the start and end times of the song.",
          style: text.paragraph,
        ),
        const SizedBox(height: 12),
        RangeSlider(
          min: 0,
          max: max,
          values: _range,
          labels: RangeLabels(_format(_range.start), _format(_range.end)),
          onChanged: _isTrimming
              ? null
              : (values) => setState(() => _range = values),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_format(_range.start), style: text.help),
            Text(
              "${_format(_range.end - _range.start)} long",
              style: text.help,
            ),
            Text(_format(_range.end), style: text.help),
          ],
        ),
        const SizedBox(height: 8),
        ToxenCheckbox(
          value: _showMilliseconds,
          label: "Show milliseconds",
          onChanged: (value) => setState(() => _showMilliseconds = value),
        ),
        if (_isTrimming) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(value: _progress > 0 ? _progress : null),
        ],
      ],
    );
  }
}

/// Converts [song]'s media to MP3 next to it and makes that its media
/// (`YTD-10`, Toxen3 `convertToMp3`), with a progress toast.
Future<void> convertSongToMp3(BuildContext context, Song song) async {
  final tools = ToxenScope.of(context).platform.mediaTools;
  final location = _locate(song);
  if (location == null) return;
  final dot = location.media.lastIndexOf(".");
  final slash = location.media.lastIndexOf("/");
  final stem = dot > slash ? location.media.substring(0, dot) : location.media;
  final relative = "$stem.mp3";
  final output = song.storage?.fileLocation(song, relative);
  if (relative == location.media) {
    Notify.log("${song.displayName} is already an MP3.");
    return;
  }
  if (output == null) {
    Notify.error("The song's folder isn't on disk.");
    return;
  }
  final toast = Notify.notify(
    title: "Converting ${song.displayName} to MP3",
    message: "0% complete",
    expiresIn: null,
    disableClose: true,
    progress: 0,
  );
  try {
    await tools.convert(
      location.input,
      output,
      onProgress: (fraction) => toast.update(
        message: "${(fraction * 100).round()}% complete",
        progress: fraction,
      ),
    );
    if (!context.mounted) return;
    await _useMedia(context, song, relative);
    Notify.log(
      "Converted ${song.displayName} to MP3",
      expiresIn: const Duration(seconds: 3),
    );
  } on ToxenException catch (error) {
    Notify.error("Failed to convert to MP3: ${error.message}");
  } finally {
    toast.close();
  }
}

/// Whether [convertAllNecessary] is running, so a second press waits for it.
bool _isConvertingAll = false;

/// Converts every local song whose media needs ffmpeg to play to MP3
/// (`LIB-24`, Toxen3 "Convert all necessary audio files"), three at a time,
/// with a toast per song and an overall one that can cancel the rest.
Future<void> convertAllNecessary(BuildContext context) async {
  if (_isConvertingAll) {
    Notify.log("Already converting all necessary audio files.");
    return;
  }
  final scope = ToxenScope.of(context);
  final tools = scope.platform.mediaTools;
  final player = scope.player;
  if (await tools.findFfmpeg() == null) {
    Notify.error(
      "Converting needs ffmpeg. Install it from ffmpeg.org (or your package "
      "manager) and try again.",
    );
    return;
  }
  final converter = MediaBatchConverter(
    tools: tools,
    useMedia: (song, relative) => _useMediaWith(player, song, relative),
  );
  final songs = converter.needingConversion(SongLibrary.songs);
  if (songs.isEmpty) {
    Notify.log("No songs need converting.");
    return;
  }

  _isConvertingAll = true;
  final cancel = ToolCancelToken();
  final overall = Notify.notify(
    title: "Converting all necessary",
    message: "0% complete\n0 / ${songs.length}",
    expiresIn: null,
    disableClose: true,
    progress: 0,
    actions: [
      ToastAction(
        label: "Cancel",
        closesToast: false,
        onPressed: cancel.cancel,
      ),
    ],
  );
  final toasts = <Song, ToxenToast>{};
  try {
    final result = await converter.run(
      songs,
      cancel: cancel,
      onSongStarted: (song) => toasts[song] = Notify.notify(
        title: "Converting ${song.displayName} to MP3",
        message: "0% complete",
        expiresIn: null,
        disableClose: true,
        progress: 0,
      ),
      onSongProgress: (song, fraction) => toasts[song]?.update(
        message: "${(fraction * 100).round()}% complete",
        progress: fraction,
      ),
      onSongFinished: (song, error) {
        toasts.remove(song)?.close();
        if (error != null) {
          Notify.error('Failed to convert "${song.displayName}": $error');
        }
      },
      onProgress: (finished, total) => overall.update(
        message:
            "${(finished / total * 100).round()}% complete\n$finished / $total",
        progress: finished / total,
      ),
    );
    final failed = result.failed.isEmpty
        ? ""
        : " ${result.failed.length} failed.";
    if (result.isCancelled) {
      Notify.warn(
        "Cancelled converting. Converted ${result.converted} of "
        "${result.total} songs.$failed",
      );
    } else {
      Notify.notify(
        title: "Converted all songs",
        message:
            "Converted ${result.converted} songs to the new format.$failed",
        expiresIn: Notify.defaultDuration,
      );
    }
  } finally {
    for (final toast in toasts.values) {
      toast.close();
    }
    overall.close();
    _isConvertingAll = false;
  }
}
