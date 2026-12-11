import "dart:async";
import "dart:io";
import "dart:typed_data";

import "../toxen_exception.dart";
import "media_tools.dart";

/// Decodes the first audio track of [inputPath] with the [ffmpeg]
/// executable to mono signed 16-bit little-endian PCM at [sampleRate] Hz,
/// and passes the bytes to [onChunk] as ffmpeg pipes them out. A chunk can
/// end in the middle of a sample.
///
/// Nothing is held in memory here and the decoding runs in another
/// process. [maxLength] stops after that much audio. Throws a
/// [MediaToolsException] when ffmpeg can't start, fails or runs longer than
/// [timeout], and [MediaToolsCancelled] after [cancel].
Future<void> pipeFfmpegMonoPcm16({
  required String ffmpeg,
  required String inputPath,
  required int sampleRate,
  required void Function(Uint8List chunk) onChunk,
  required Duration timeout,
  Duration? maxLength,
  ToolCancelToken? cancel,
}) async {
  if (cancel?.isCancelled ?? false) throw const MediaToolsCancelled();
  final Process process;
  try {
    process = await Process.start(ffmpeg, [
      "-nostdin",
      "-v",
      "error",
      "-i",
      inputPath,
      "-vn",
      "-ac",
      "1",
      "-ar",
      "$sampleRate",
      if (maxLength != null) ...[
        "-t",
        "${maxLength.inMicroseconds / Duration.microsecondsPerSecond}",
      ],
      "-f",
      "s16le",
      "-acodec",
      "pcm_s16le",
      "pipe:1",
    ]);
  } on ProcessException catch (error) {
    throw MediaToolsException(
      "ffmpeg couldn't start: ${error.message}",
      cause: error,
    );
  }
  var timedOut = false;
  final timer = Timer(timeout, () {
    timedOut = true;
    process.kill();
  });
  cancel?.attach(process.kill);
  final errors = StringBuffer();
  final errorDone = process.stderr.listen((chunk) {
    if (errors.length < 2000) errors.write(String.fromCharCodes(chunk));
  }).asFuture<void>();
  try {
    await for (final chunk in process.stdout) {
      onChunk(chunk is Uint8List ? chunk : Uint8List.fromList(chunk));
    }
    await errorDone;
    final exitCode = await process.exitCode;
    if (cancel?.isCancelled ?? false) throw const MediaToolsCancelled();
    if (timedOut) {
      throw MediaToolsException(
        "ffmpeg took longer than ${timeout.inSeconds} s to read the audio.",
      );
    }
    if (exitCode != 0) {
      throw MediaToolsException(
        "ffmpeg couldn't read the audio: ${errors.toString().trim()}",
      );
    }
  } finally {
    cancel?.detach();
    timer.cancel();
    process.kill();
  }
}
