import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;

import "package:path/path.dart" as p;

import "../media_formats.dart";
import "../toxen_exception.dart";
import "media_tools.dart";
import "tool_process.dart";
import "whisper_runner.dart";
import "ytdlp_runner.dart";

/// [MediaTools] that runs ffmpeg, yt-dlp and Whisper as processes. Desktop
/// only: created by `toxen_platform_io.dart`.
///
/// Converted files go into [tempFolder] and are named after the source path
/// and its modification time, so playing the same file again reuses the
/// conversion while it exists. Every [transcodeForPlayback] is a hold on its
/// file, and the file is deleted when the last hold is released, so two
/// plays of one song never delete each other's file. [findFfmpeg] also
/// deletes the files a crashed run left behind.
final class ProcessMediaTools implements MediaTools {
  /// Creates tools that keep converted files in [tempFolder] and look for
  /// ffmpeg, yt-dlp and whisper in [toolsFolder] after the `PATH`.
  /// [startProcess] runs them, [lookUp] searches the `PATH` and [download]
  /// fetches yt-dlp; tests replace all three.
  ProcessMediaTools({
    required this.tempFolder,
    required this.toolsFolder,
    this.startProcess = startToolProcess,
    this.lookUp = lookUpOnPath,
    FileDownloader download = downloadFile,
    LatestVersionFetcher fetchLatestYtdlp = fetchLatestYtdlpVersion,
  }) {
    _ytdlp = YtdlpRunner(
      tempFolder: p.join(tempFolder, "downloads"),
      toolsFolder: toolsFolder,
      startProcess: startProcess,
      lookUp: lookUp,
      ffmpegPath: () => _ffmpeg,
      download: download,
      fetchLatestVersion: fetchLatestYtdlp,
    );
    _whisper = WhisperRunner(
      tempFolder: p.join(tempFolder, "whisper"),
      toolsFolder: toolsFolder,
      startProcess: startProcess,
      lookUp: lookUp,
      probeDuration: probeDuration,
    );
  }

  /// Absolute path of the folder for converted files.
  final String tempFolder;

  /// Absolute path of the app's own tools folder, where an installed ffmpeg
  /// would live.
  final String toolsFolder;

  /// Runs ffmpeg; [startToolProcess] unless a test replaces it.
  final ProcessStarter startProcess;

  /// Searches the `PATH`; [lookUpOnPath] unless a test replaces it.
  final PathLookup lookUp;

  late final YtdlpRunner _ytdlp;
  late final WhisperRunner _whisper;
  String? _ffmpeg;
  bool _isSwept = false;

  /// Conversions running now, by output base path (no extension), so two
  /// plays of one file share a single ffmpeg run.
  final _running = <String, _Conversion>{};

  /// Holds on each converted file, by base path: handles given out and not
  /// released yet, plus calls still waiting for theirs.
  final _holds = <String, int>{};

  /// The handles given out and not released yet.
  final _issued = Set<TranscodedMedia>.identity();

  /// Deletions running now, by base path. A new [transcodeForPlayback] of the
  /// same file waits for them and converts it again.
  final _deleting = <String, Future<void>>{};

  // Example: `  Duration: 00:03:12.34, start: 0.000000, bitrate: 320 kb/s`
  static final _durationPattern = RegExp(
    r"Duration:\s*(\d+):(\d{2}):(\d{2}(?:\.\d+)?)",
  );

  // Example: `size=  1024KiB time=00:01:02.33 bitrate=1411.2kbits/s speed=60x`
  static final _timePattern = RegExp(
    r"time=\s*(\d+):(\d{2}):(\d{2}(?:\.\d+)?)",
  );

  // Example: `  Stream #0:0(eng): Audio: opus, 48000 Hz, stereo, fltp`
  static final _audioStreamPattern = RegExp(
    r"Stream #\d+:\d+.*?: Audio: (\w+)",
  );

  // Example: `3f9a0c2b7d1e4a65-1762600000000.ogg.tmp-k3j9x0a2`
  static final _outputPattern = RegExp(
    r"^([0-9a-f]{16}-\d+)\.(?:ogg|wav)(?:\.tmp-[a-z0-9]{8})?$",
  );

  /// Matroska containers, whose Opus or Vorbis audio is copied into Ogg.
  static const _remuxExtensions = {".webm", ".mka", ".mkv"};

  /// The first bytes of every Matroska and WebM file (the EBML header ID).
  static const _ebmlMagic = [0x1A, 0x45, 0xDF, 0xA3];

  /// Codecs that soloud decodes from Ogg, as ffmpeg names them.
  static const _oggCodecs = {"opus", "vorbis"};

  static bool get _isWindows => Platform.isWindows;

  static String get _binaryName => _isWindows ? "ffmpeg.exe" : "ffmpeg";

  @override
  bool get canTranscode => _ffmpeg != null;

  @override
  bool get canDecodeForPlayback => _ffmpeg != null;

  /// Looks for ffmpeg as [MediaTools.findFfmpeg] says. The first call also
  /// deletes converted files left in [tempFolder] by a run that crashed.
  @override
  Future<String?> findFfmpeg() async {
    _ffmpeg = await findTool("ffmpeg", toolsFolder, lookUp);
    if (!_isSwept) {
      _isSwept = true;
      await _sweep();
    }
    return _ffmpeg;
  }

  /// Deletes the converted and half-written files in [tempFolder] that
  /// nothing in this run holds.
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

  @override
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  }) async {
    final ffmpeg = _ffmpeg;
    if (ffmpeg == null) throw MediaToolsException(_missingMessage(inputPath));
    final FileStat stat;
    try {
      stat = await File(inputPath).stat();
    } on FileSystemException catch (error) {
      throw MediaToolsException(
        "Could not read ${p.basename(inputPath)} to convert it. Check that "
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
    // Held before the first await, so a release of the same file can't
    // delete it under this call.
    _holds.update(base, (count) => count + 1, ifAbsent: () => 1);
    var isIssued = false;
    try {
      final deleting = _deleting[base];
      if (deleting != null) await deleting;
      final path = await _outputFor(ffmpeg, inputPath, base, onProgress);
      final media = TranscodedMedia(sourcePath: inputPath, path: path);
      _issued.add(media);
      isIssued = true;
      return media;
    } finally {
      if (!isIssued) _dropHold(base);
    }
  }

  /// The converted file for [base]: an existing one, the result of the
  /// conversion already running, or a new conversion.
  Future<String> _outputFor(
    String ffmpeg,
    String inputPath,
    String base,
    void Function(double fraction)? onProgress,
  ) async {
    var conversion = _running[base];
    if (conversion == null) {
      for (final ext in [".ogg", ".wav"]) {
        if (!await File("$base$ext").exists()) continue;
        onProgress?.call(1);
        return "$base$ext";
      }
      conversion = _running[base];
    }
    if (conversion == null) {
      final created = _Conversion();
      _running[base] = created;
      created.result = _runConversion(ffmpeg, inputPath, base, created);
      conversion = created;
    }
    if (onProgress != null) conversion.listeners.add(onProgress);
    try {
      return await conversion.result;
    } finally {
      conversion.listeners.remove(onProgress);
    }
  }

  Future<String> _runConversion(
    String ffmpeg,
    String inputPath,
    String base,
    _Conversion conversion,
  ) async {
    try {
      return await _convert(ffmpeg, inputPath, base, conversion.report);
    } finally {
      _running.remove(base);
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

  /// Copies the audio of Matroska files (by extension, or by their first
  /// bytes when the extension is wrong) into Ogg when it is Opus or Vorbis,
  /// which soloud decodes itself; anything else becomes 16-bit WAV.
  Future<String> _convert(
    String ffmpeg,
    String inputPath,
    String base,
    void Function(double fraction) onProgress,
  ) async {
    await Directory(tempFolder).create(recursive: true);
    if (_remuxExtensions.contains(extensionOf(inputPath)) ||
        await _isMatroska(inputPath)) {
      try {
        return await _runFfmpeg(
          ffmpeg,
          inputPath,
          "$base.ogg",
          const ["-map", "0:a:0", "-c:a", "copy", "-f", "ogg"],
          onProgress,
          audioCodecs: _oggCodecs,
        );
      } on MediaToolsException {
        // Not Opus or Vorbis: decode it instead.
      }
    }
    return _runFfmpeg(ffmpeg, inputPath, "$base.wav", const [
      "-acodec",
      "pcm_s16le",
      "-ac",
      "2",
      "-ar",
      "44100",
      "-f",
      "wav",
    ], onProgress);
  }

  /// Whether [path] starts with the EBML magic of Matroska and WebM.
  static Future<bool> _isMatroska(String path) async {
    try {
      final file = await File(path).open();
      try {
        final head = await file.read(_ebmlMagic.length);
        if (head.length < _ebmlMagic.length) return false;
        for (var i = 0; i < _ebmlMagic.length; i++) {
          if (head[i] != _ebmlMagic[i]) return false;
        }
        return true;
      } finally {
        await file.close();
      }
    } on FileSystemException {
      return false;
    }
  }

  /// Runs ffmpeg from [inputPath] to [outputPath] with [outputArgs], through
  /// a temp file renamed into place when done. With [audioCodecs], fails
  /// unless the input's first audio stream is one of them.
  ///
  /// [inputArgs] go before `-i`. Video is dropped unless [keepVideo].
  /// [tempPath] names the temp file; it must keep the extension of
  /// [outputPath] when [outputArgs] don't name the format. Progress is
  /// measured against [expectedLength], else the input's length.
  Future<String> _runFfmpeg(
    String ffmpeg,
    String inputPath,
    String outputPath,
    List<String> outputArgs,
    void Function(double fraction) onProgress, {
    Set<String>? audioCodecs,
    List<String> inputArgs = const [],
    bool keepVideo = false,
    String? tempPath,
    Duration? expectedLength,
    ToolCancelToken? cancel,
  }) async {
    final temp = tempPath ?? "$outputPath.tmp-${_randomSuffix()}";
    Duration? total = expectedLength;
    String? codec; // The input's first audio stream, listed before output's
    final ToolResult result;
    try {
      result = await runTool(
        startProcess,
        ffmpeg,
        [
          "-hide_banner",
          "-nostdin",
          "-y",
          ...inputArgs,
          "-i",
          inputPath,
          if (!keepVideo) "-vn",
          ...outputArgs,
          temp,
        ],
        onStderr: (line) {
          total ??= _parseTime(_durationPattern.firstMatch(line));
          codec ??= _audioStreamPattern.firstMatch(line)?.group(1);
          final time = _parseTime(_timePattern.firstMatch(line));
          final length = total;
          if (time != null && length != null && length > Duration.zero) {
            onProgress(
              (time.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0),
            );
          }
        },
        cancel: cancel,
        missingMessage: _missingMessage(inputPath),
      );
    } on MediaToolsException {
      await _deleteQuietly(temp);
      rethrow;
    }
    if (result.exitCode != 0) {
      await _deleteQuietly(temp);
      final tail = result.tail;
      throw MediaToolsException(
        "ffmpeg could not convert ${p.basename(inputPath)} (exit code "
        "${result.exitCode}: ${tail.isEmpty ? "no output" : tail.last}). Check "
        "that the file plays in another player, or convert it to MP3 or FLAC.",
      );
    }
    if (audioCodecs != null && !audioCodecs.contains(codec)) {
      await _deleteQuietly(temp);
      throw MediaToolsException(
        "The audio of ${p.basename(inputPath)} is ${codec ?? "unknown"}, "
        "which Toxen can't play from Ogg.",
      );
    }
    try {
      await File(temp).rename(outputPath);
    } on FileSystemException catch (error) {
      await _deleteQuietly(temp);
      throw MediaToolsException(
        "Could not save the converted ${p.basename(inputPath)} as "
        "$outputPath. Check that the folder is writable and the disk isn't "
        "full.",
        cause: error,
      );
    }
    onProgress(1);
    return outputPath;
  }

  /// Extensions whose files keep their video when converted or trimmed.
  static const _videoExtensions = {
    ".mp4",
    ".mkv",
    ".webm",
    ".mov",
    ".avi",
    ".m4v",
  };

  /// A temp name beside [outputPath] that keeps its extension.
  static String _tempBeside(String outputPath) =>
      "${p.withoutExtension(outputPath)}.tmp-${_randomSuffix()}"
      "${p.extension(outputPath)}";

  String _requireFfmpeg(String inputPath) {
    final ffmpeg = _ffmpeg;
    if (ffmpeg == null) throw MediaToolsException(_missingMessage(inputPath));
    return ffmpeg;
  }

  @override
  Future<Duration?> probeDuration(String path) async {
    final ffmpeg = _ffmpeg;
    if (ffmpeg == null) return null;
    try {
      // ffmpeg prints the input's length, then fails for lack of an output
      Duration? length;
      await runTool(
        startProcess,
        ffmpeg,
        ["-hide_banner", "-nostdin", "-i", path],
        onStderr: (line) =>
            length ??= _parseTime(_durationPattern.firstMatch(line)),
        missingMessage: _missingMessage(path),
      );
      return length;
    } on MediaToolsException {
      return null;
    }
  }

  @override
  Future<void> trim(
    String inputPath,
    String outputPath, {
    required Duration start,
    required Duration end,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final ffmpeg = _requireFfmpeg(inputPath);
    if (end <= start) {
      throw const MediaToolsException(
        "The end of the trim must be after its start.",
      );
    }
    final length = end - start;
    // Seconds with fractions; -ss before -i seeks the input, as Toxen3 did
    String seconds(Duration value) =>
        (value.inMicroseconds / 1e6).toStringAsFixed(3);
    await _runFfmpeg(
      ffmpeg,
      inputPath,
      outputPath,
      ["-t", seconds(length)],
      onProgress ?? (_) {},
      inputArgs: ["-ss", seconds(start)],
      keepVideo: true,
      tempPath: _tempBeside(outputPath),
      expectedLength: length,
      cancel: cancel,
    );
  }

  @override
  Future<void> convert(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final ffmpeg = _requireFfmpeg(inputPath);
    await _runFfmpeg(
      ffmpeg,
      inputPath,
      outputPath,
      const [],
      onProgress ?? (_) {},
      keepVideo: _videoExtensions.contains(
        p.extension(outputPath).toLowerCase(),
      ),
      tempPath: _tempBeside(outputPath),
      cancel: cancel,
    );
  }

  //#region yt-dlp

  @override
  bool get canDownload => _ytdlp.isFound;

  @override
  Future<String?> findYtdlp() => _ytdlp.find();

  @override
  Future<String> installYtdlp({void Function(double fraction)? onProgress}) =>
      _ytdlp.install(onProgress: onProgress);

  @override
  Future<bool> checkYtdlpUpdate({void Function()? onUpdating}) =>
      _ytdlp.checkUpdate(onUpdating: onUpdating);

  @override
  Future<List<OnlineVideo>> fetchVideoInfo(String url) =>
      _ytdlp.fetchVideoInfo(url);

  @override
  Future<List<OnlineVideo>> fetchPlaylist(String url) =>
      _ytdlp.fetchPlaylist(url);

  @override
  Future<DownloadedMedia> downloadAudio(
    OnlineVideo video, {
    String? subtitleLanguage,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) => _ytdlp.downloadAudio(
    video,
    subtitleLanguage: subtitleLanguage,
    onProgress: onProgress,
    cancel: cancel,
  );

  //#endregion

  //#region Whisper

  @override
  bool get canTranscribe => _whisper.isFound;

  @override
  Future<String?> findWhisper() => _whisper.find();

  @override
  Future<String> transcribe(
    String mediaPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) => _whisper.transcribe(mediaPath, onProgress: onProgress, cancel: cancel);

  //#endregion

  @override
  Future<void> convertToOgg(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
  }) async {
    final ffmpeg = _ffmpeg;
    if (ffmpeg == null) throw MediaToolsException(_missingMessage(inputPath));
    // ffmpeg's default codec for Ogg, as Toxen3's fluent-ffmpeg call
    await _runFfmpeg(ffmpeg, inputPath, outputPath, const [
      "-f",
      "ogg",
    ], onProgress ?? (_) {});
  }

  @override
  Future<void> release(TranscodedMedia media) async {
    if (!p.isWithin(tempFolder, media.path)) return;
    final base = p.withoutExtension(media.path);
    if (_issued.remove(media)) {
      _dropHold(base);
      if (_holds.containsKey(base)) return;
    } else if (_holds.containsKey(base)) {
      // Released twice, or made by another instance, while plays hold it.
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

  String _missingMessage(String inputPath) {
    final name = p.basename(inputPath);
    final install = Platform.isLinux
        ? "Install it with your package manager (`sudo pacman -S ffmpeg` or "
              "`sudo apt install ffmpeg`)"
        : "Install ffmpeg and add it to your PATH, or put $_binaryName in "
              "$toolsFolder";
    return "$name needs ffmpeg to play, and ffmpeg wasn't found. $install, "
        "then restart Toxen.";
  }

  static Duration? _parseTime(RegExpMatch? match) {
    if (match == null) return null;
    final hours = int.parse(match.group(1)!);
    final minutes = int.parse(match.group(2)!);
    final seconds = double.parse(match.group(3)!);
    return Duration(
      microseconds: ((hours * 3600 + minutes * 60 + seconds) * 1e6).round(),
    );
  }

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

/// One running ffmpeg conversion and the callers waiting for it.
final class _Conversion {
  /// Completes with the converted file's path.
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
