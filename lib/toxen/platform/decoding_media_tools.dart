import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;

import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "media_tools.dart";
import "no_media_tools.dart";
import "pcm_decoder.dart";

/// [MediaTools] for Android and iOS, which have no ffmpeg (`FMT-04`).
///
/// [transcodeForPlayback] decodes the audio soloud can't open (Matroska,
/// WebM, AIFF and the sound of `.mkv` and `.mov` videos) to a WAV with
/// [decoder]. AVI, WMA and the other formats only ffmpeg reads still fail,
/// with the decoder's reason. Everything else is [NoMediaTools]: no trim,
/// convert, yt-dlp or Whisper, and [canTranscode] stays `false` because the
/// callers that check it want ffmpeg's conversions.
///
/// Decoded files are shared and freed as in `ProcessMediaTools`: named after
/// the source path and its modification time in [tempFolder], held once per
/// handle, and deleted when the last handle is released. [findFfmpeg] and
/// the first decode delete files a crashed run left behind.
final class DecodingMediaTools implements MediaTools {
  /// Creates tools that decode with [decoder] into [tempFolder].
  DecodingMediaTools({required this.tempFolder, required this.decoder});

  /// Absolute path of the folder for decoded files.
  final String tempFolder;

  /// Decodes the media to WAV.
  final PcmDecoder decoder;

  static const _rest = NoMediaTools();

  Future<void>? _sweeping;

  /// Decodes running now, by output base path (no extension), so two plays
  /// of one file share a single decode.
  final _running = <String, _Decode>{};

  /// Holds on each decoded file, by base path: handles given out and not
  /// released yet, plus calls still waiting for theirs.
  final _holds = <String, int>{};

  /// The handles given out and not released yet.
  final _issued = Set<TranscodedMedia>.identity();

  /// Deletions running now, by base path.
  final _deleting = <String, Future<void>>{};

  // Example: `3f9a0c2b7d1e4a65-1762600000000.wav.tmp-k3j9x0a2`
  static final _outputPattern = RegExp(
    r"^([0-9a-f]{16}-\d+)\.wav(?:\.tmp-[a-z0-9]{8})?$",
  );

  @override
  bool get canTranscode => false;

  @override
  bool get canDecodeForPlayback => true;

  /// There is no ffmpeg here: always `null`. The first call deletes decoded
  /// files a crashed run left in [tempFolder].
  @override
  Future<String?> findFfmpeg() async {
    await _sweepOnce();
    return null;
  }

  Future<void> _sweepOnce() => _sweeping ??= _sweep();

  /// Deletes the decoded and half-written files in [tempFolder] that nothing
  /// in this run holds.
  Future<void> _sweep() async {
    final folder = Directory(tempFolder);
    try {
      if (!await folder.exists()) return;
      await for (final entity in folder.list(followLinks: false)) {
        if (entity is! File) continue;
        final match = _outputPattern.firstMatch(p.basename(entity.path));
        if (match == null) continue;
        final base = p.join(tempFolder, match.group(1)!);
        if (_holds.containsKey(base) || _running.containsKey(base)) continue;
        await _deleteQuietly(entity.path);
      }
    } on FileSystemException {
      // An unreadable temp folder only costs disk space.
    }
  }

  /// Decodes [inputPath]'s audio to a WAV, as [MediaTools.transcodeForPlayback]
  /// says. Throws a [MediaToolsException] naming the file and the reason
  /// when the decoder can't read it.
  @override
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  }) async {
    await _sweepOnce();
    final FileStat stat;
    try {
      stat = await File(inputPath).stat();
    } on FileSystemException catch (error) {
      throw MediaToolsException(
        "Could not read ${p.basename(inputPath)} to decode it. Check that "
        "the file still exists.",
        cause: error,
      );
    }
    if (stat.type == FileSystemEntityType.notFound) {
      throw MediaToolsException(
        "${p.basename(inputPath)} doesn't exist anymore. Re-import the song "
        "or pick its media file again.",
      );
    }
    final base = p.join(
      tempFolder,
      "${_fnv1a(inputPath)}-${stat.modified.millisecondsSinceEpoch}",
    );
    // Held before the next await, so a release of the same file can't
    // delete it under this call.
    _holds.update(base, (count) => count + 1, ifAbsent: () => 1);
    var isIssued = false;
    try {
      final deleting = _deleting[base];
      if (deleting != null) await deleting;
      final path = await _outputFor(inputPath, base, onProgress);
      final media = TranscodedMedia(sourcePath: inputPath, path: path);
      _issued.add(media);
      isIssued = true;
      return media;
    } finally {
      if (!isIssued) _dropHold(base);
    }
  }

  /// The decoded file for [base]: an existing one, the result of the decode
  /// already running, or a new decode.
  Future<String> _outputFor(
    String inputPath,
    String base,
    void Function(double fraction)? onProgress,
  ) async {
    final output = "$base.wav";
    var decode = _running[base];
    if (decode == null && await File(output).exists()) {
      onProgress?.call(1);
      return output;
    }
    decode ??= _running[base];
    if (decode == null) {
      final created = _Decode();
      _running[base] = created;
      created.result = _runDecode(inputPath, output, created);
      decode = created;
    }
    if (onProgress != null) decode.listeners.add(onProgress);
    try {
      return await decode.result;
    } finally {
      decode.listeners.remove(onProgress);
    }
  }

  /// Decodes into a temp file next to [output] and renames it once done, so
  /// [output] only ever holds a complete WAV.
  Future<String> _runDecode(
    String inputPath,
    String output,
    _Decode decode,
  ) async {
    final partial = "$output.tmp-${_randomSuffix()}";
    try {
      await Directory(tempFolder).create(recursive: true);
      await decoder.decodeToWav(inputPath, partial, onProgress: decode.report);
      await File(partial).rename(output);
      return output;
    } on MediaToolsException catch (error) {
      await _deleteQuietly(partial);
      if (error is MediaToolsCancelled) rethrow;
      throw MediaToolsException(
        "Could not play ${p.basename(inputPath)}. ${error.message}",
        cause: error,
      );
    } on FileSystemException catch (error) {
      await _deleteQuietly(partial);
      throw MediaToolsException(
        "Could not save the decoded audio of ${p.basename(inputPath)}. "
        "Check that the device has free space.",
        cause: error,
      );
    } finally {
      _running.remove(p.withoutExtension(output));
    }
  }

  void _dropHold(String base) {
    final count = (_holds[base] ?? 1) - 1;
    if (count > 0) {
      _holds[base] = count;
    } else {
      _holds.remove(base);
    }
  }

  @override
  Future<void> release(TranscodedMedia media) async {
    if (!p.isWithin(tempFolder, media.path)) return;
    final base = p.withoutExtension(media.path);
    if (_issued.remove(media)) {
      _dropHold(base);
      if (_holds.containsKey(base)) return;
    } else if (_holds.containsKey(base)) {
      // Released twice while other plays hold it.
      return;
    }
    final deleting = _deleteQuietly(media.path);
    _deleting[base] = deleting;
    try {
      await deleting;
    } finally {
      if (identical(_deleting[base], deleting)) {
        unawaited(_deleting.remove(base));
      }
    }
  }

  //#region Not available without ffmpeg

  @override
  Future<void> convertToOgg(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
  }) => _rest.convertToOgg(inputPath, outputPath, onProgress: onProgress);

  @override
  Future<Duration?> probeDuration(String path) => _rest.probeDuration(path);

  @override
  Future<void> trim(
    String inputPath,
    String outputPath, {
    required Duration start,
    required Duration end,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) => _rest.trim(
    inputPath,
    outputPath,
    start: start,
    end: end,
    onProgress: onProgress,
    cancel: cancel,
  );

  @override
  Future<void> convert(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) => _rest.convert(
    inputPath,
    outputPath,
    onProgress: onProgress,
    cancel: cancel,
  );

  @override
  bool get canDownload => _rest.canDownload;

  @override
  Future<String?> findYtdlp() => _rest.findYtdlp();

  @override
  Future<String> installYtdlp({void Function(double fraction)? onProgress}) =>
      _rest.installYtdlp(onProgress: onProgress);

  @override
  Future<bool> checkYtdlpUpdate({void Function()? onUpdating}) =>
      _rest.checkYtdlpUpdate(onUpdating: onUpdating);

  @override
  Future<List<OnlineVideo>> fetchVideoInfo(String url) =>
      _rest.fetchVideoInfo(url);

  @override
  Future<List<OnlineVideo>> fetchPlaylist(String url) =>
      _rest.fetchPlaylist(url);

  @override
  Future<DownloadedMedia> downloadAudio(
    OnlineVideo video, {
    String? subtitleLanguage,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) => _rest.downloadAudio(
    video,
    subtitleLanguage: subtitleLanguage,
    onProgress: onProgress,
    cancel: cancel,
  );

  @override
  bool get canTranscribe => _rest.canTranscribe;

  @override
  Future<String?> findWhisper() => _rest.findWhisper();

  @override
  Future<String> transcribe(
    String mediaPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) => _rest.transcribe(mediaPath, onProgress: onProgress, cancel: cancel);

  //#endregion

  static Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  /// 64-bit FNV-1a of [text] in hex: a stable, file-name-safe key for a path.
  static String _fnv1a(String text) {
    var hash = 0xcbf29ce484222325;
    for (final unit in utf8.encode(text)) {
      hash ^= unit;
      hash *= 0x100000001b3;
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, "0");
  }

  static String _randomSuffix() {
    final random = math.Random();
    return List.generate(
      8,
      (_) => "abcdefghijklmnopqrstuvwxyz0123456789"[random.nextInt(36)],
    ).join();
  }
}

/// One running decode and the callers waiting for it.
final class _Decode {
  /// Completes with the decoded file's path.
  late final Future<String> result;

  /// The progress callbacks of every waiting caller.
  final listeners = <void Function(double fraction)>[];

  /// Passes [fraction] to every listener.
  void report(double fraction) {
    for (final listener in [...listeners]) {
      listener(fraction);
    }
  }
}
