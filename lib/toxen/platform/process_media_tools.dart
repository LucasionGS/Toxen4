import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;

import "package:path/path.dart" as p;

import "../media_formats.dart";
import "../toxen_exception.dart";
import "media_tools.dart";

/// Starts a process, as [Process.start] does.
typedef ProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// [MediaTools] that runs ffmpeg as a process. Desktop only: created by
/// `toxen_platform_io.dart`.
///
/// Converted files go into [tempFolder] and are named after the source path
/// and its modification time, so playing the same file again reuses the
/// conversion while it exists. Every [transcodeForPlayback] is a hold on its
/// file, and the file is deleted when the last hold is released, so two
/// plays of one song never delete each other's file. [findFfmpeg] also
/// deletes the files a crashed run left behind.
final class ProcessMediaTools implements MediaTools {
  /// Creates tools that keep converted files in [tempFolder] and look for
  /// ffmpeg in [toolsFolder] after the `PATH`. [startProcess] runs ffmpeg.
  ProcessMediaTools({
    required this.tempFolder,
    required this.toolsFolder,
    this.startProcess = Process.start,
  });

  /// Absolute path of the folder for converted files.
  final String tempFolder;

  /// Absolute path of the app's own tools folder, where an installed ffmpeg
  /// would live.
  final String toolsFolder;

  /// Runs ffmpeg; [Process.start] unless a test replaces it.
  final ProcessStarter startProcess;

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

  /// Looks for ffmpeg as [MediaTools.findFfmpeg] says. The first call also
  /// deletes converted files left in [tempFolder] by a run that crashed.
  @override
  Future<String?> findFfmpeg() async {
    _ffmpeg = await _findOnPath() ?? await _findInToolsFolder();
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

  Future<String?> _findOnPath() async {
    try {
      final result = await Process.run(_isWindows ? "where" : "which", [
        "ffmpeg",
      ]);
      if (result.exitCode != 0) return null;
      final lines = const LineSplitter()
          .convert(result.stdout as String)
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty);
      if (lines.isEmpty) return null;
      final path = lines.first;
      return await File(path).exists() ? path : null;
    } on ProcessException {
      return null;
    }
  }

  Future<String?> _findInToolsFolder() async {
    final path = p.join(toolsFolder, _binaryName);
    return await File(path).exists() ? path : null;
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
  Future<String> _runFfmpeg(
    String ffmpeg,
    String inputPath,
    String outputPath,
    List<String> outputArgs,
    void Function(double fraction) onProgress, {
    Set<String>? audioCodecs,
  }) async {
    final tempPath = "$outputPath.tmp-${_randomSuffix()}";
    final Process process;
    try {
      process = await startProcess(ffmpeg, [
        "-hide_banner",
        "-nostdin",
        "-y",
        "-i",
        inputPath,
        "-vn",
        ...outputArgs,
        tempPath,
      ]);
    } on ProcessException catch (error) {
      throw MediaToolsException(_missingMessage(inputPath), cause: error);
    }
    unawaited(process.stdout.drain<void>());
    Duration? total;
    String? codec; // The input's first audio stream, listed before output's
    final tail = <String>[];
    await process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .expand((chunk) => chunk.split(RegExp(r"[\r\n]+")))
        .forEach((line) {
          if (line.isEmpty) return;
          tail.add(line);
          if (tail.length > 8) tail.removeAt(0);
          total ??= _parseTime(_durationPattern.firstMatch(line));
          codec ??= _audioStreamPattern.firstMatch(line)?.group(1);
          final time = _parseTime(_timePattern.firstMatch(line));
          final length = total;
          if (time != null && length != null && length > Duration.zero) {
            onProgress(
              (time.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0),
            );
          }
        });
    final exitCode = await process.exitCode;
    if (exitCode != 0) {
      await _deleteQuietly(tempPath);
      throw MediaToolsException(
        "ffmpeg could not convert ${p.basename(inputPath)} (exit code "
        "$exitCode: ${tail.isEmpty ? "no output" : tail.last}). Check that "
        "the file plays in another player, or convert it to MP3 or FLAC.",
      );
    }
    if (audioCodecs != null && !audioCodecs.contains(codec)) {
      await _deleteQuietly(tempPath);
      throw MediaToolsException(
        "The audio of ${p.basename(inputPath)} is ${codec ?? "unknown"}, "
        "which Toxen can't play from Ogg.",
      );
    }
    try {
      await File(tempPath).rename(outputPath);
    } on FileSystemException catch (error) {
      await _deleteQuietly(tempPath);
      throw MediaToolsException(
        "Could not save the converted ${p.basename(inputPath)} in "
        "$tempFolder. Check that the folder is writable and the disk isn't "
        "full.",
        cause: error,
      );
    }
    onProgress(1);
    return outputPath;
  }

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
