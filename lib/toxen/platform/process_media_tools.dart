import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;

import "package:path/path.dart" as p;

import "../media_formats.dart";
import "../toxen_exception.dart";
import "media_tools.dart";

/// [MediaTools] that runs ffmpeg as a process. Desktop only: created by
/// `toxen_platform_io.dart`.
///
/// Converted files go into [tempFolder] and are named after the source path
/// and its modification time, so playing the same file again reuses the
/// conversion while it exists.
final class ProcessMediaTools implements MediaTools {
  /// Creates tools that keep converted files in [tempFolder] and look for
  /// ffmpeg in [toolsFolder] after the `PATH`.
  ProcessMediaTools({required this.tempFolder, required this.toolsFolder});

  /// Absolute path of the folder for converted files.
  final String tempFolder;

  /// Absolute path of the app's own tools folder, where an installed ffmpeg
  /// would live.
  final String toolsFolder;

  String? _ffmpeg;

  /// Conversions running now, by output path, so two plays of one file share
  /// a single ffmpeg run.
  final _running = <String, Future<TranscodedMedia>>{};

  // Example: `  Duration: 00:03:12.34, start: 0.000000, bitrate: 320 kb/s`
  static final _durationPattern = RegExp(
    r"Duration:\s*(\d+):(\d{2}):(\d{2}(?:\.\d+)?)",
  );

  // Example: `size=  1024KiB time=00:01:02.33 bitrate=1411.2kbits/s speed=60x`
  static final _timePattern = RegExp(
    r"time=\s*(\d+):(\d{2}):(\d{2}(?:\.\d+)?)",
  );

  /// Matroska containers, whose Opus or Vorbis audio is copied into Ogg.
  static const _remuxExtensions = {".webm", ".mka", ".mkv"};

  static bool get _isWindows => Platform.isWindows;

  static String get _binaryName => _isWindows ? "ffmpeg.exe" : "ffmpeg";

  @override
  bool get canTranscode => _ffmpeg != null;

  @override
  Future<String?> findFfmpeg() async {
    _ffmpeg = await _findOnPath() ?? await _findInToolsFolder();
    return _ffmpeg;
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
    for (final ext in [".ogg", ".wav"]) {
      if (!await File("$base$ext").exists()) continue;
      onProgress?.call(1);
      return TranscodedMedia(sourcePath: inputPath, path: "$base$ext");
    }
    final running = _running[base];
    if (running != null) return await running;
    final conversion = _convert(ffmpeg, inputPath, base, onProgress);
    _running[base] = conversion;
    try {
      return await conversion;
    } finally {
      unawaited(_running.remove(base));
    }
  }

  /// Copies the audio of Matroska files into Ogg when it is Opus or Vorbis,
  /// which soloud decodes itself; anything else becomes 16-bit WAV.
  Future<TranscodedMedia> _convert(
    String ffmpeg,
    String inputPath,
    String base,
    void Function(double fraction)? onProgress,
  ) async {
    await Directory(tempFolder).create(recursive: true);
    if (_remuxExtensions.contains(extensionOf(inputPath))) {
      try {
        return await _runFfmpeg(ffmpeg, inputPath, "$base.ogg", const [
          "-map",
          "0:a:0",
          "-c:a",
          "copy",
          "-f",
          "ogg",
        ], onProgress);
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

  /// Runs ffmpeg from [inputPath] to [outputPath] with [outputArgs], through
  /// a temp file renamed into place when done.
  Future<TranscodedMedia> _runFfmpeg(
    String ffmpeg,
    String inputPath,
    String outputPath,
    List<String> outputArgs,
    void Function(double fraction)? onProgress,
  ) async {
    final tempPath = "$outputPath.tmp-${_randomSuffix()}";
    final Process process;
    try {
      process = await Process.start(ffmpeg, [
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
    final tail = <String>[];
    await process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .expand((chunk) => chunk.split(RegExp(r"[\r\n]+")))
        .forEach((line) {
          if (line.isEmpty) return;
          tail.add(line);
          if (tail.length > 8) tail.removeAt(0);
          total ??= _parseTime(_durationPattern.firstMatch(line));
          final time = _parseTime(_timePattern.firstMatch(line));
          final length = total;
          if (time != null && length != null && length > Duration.zero) {
            onProgress?.call(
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
    onProgress?.call(1);
    return TranscodedMedia(sourcePath: inputPath, path: outputPath);
  }

  @override
  Future<void> release(TranscodedMedia media) async {
    if (!p.isWithin(tempFolder, media.path)) return;
    await _deleteQuietly(media.path);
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
