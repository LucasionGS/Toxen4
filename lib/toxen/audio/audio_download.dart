import "dart:typed_data";

import "package:http/http.dart" as http;

import "audio_engine.dart";

/// Downloads the audio at [url] into memory for [AudioEngine.load] of a
/// [UrlAudioSource] (`PB-25`).
///
/// [onProgress] gets the downloaded fraction from 0 to 1 when the server
/// sends a length. [name] labels the track in errors, which never contain
/// [url] because it may hold a token.
///
/// Throws an [AudioEngineException] of kind [AudioEngineErrorKind.download]
/// when the request fails or the server answers with an error.
Future<Uint8List> fetchAudioBytes(
  http.Client client,
  String url, {
  required String name,
  void Function(double fraction)? onProgress,
}) async {
  final Uri uri;
  try {
    uri = Uri.parse(url);
  } on FormatException catch (error) {
    throw AudioEngineException(
      "The stream address of $name isn't valid. Try playing it again.",
      cause: error,
      kind: AudioEngineErrorKind.download,
    );
  }

  try {
    final response = await client.send(http.Request("GET", uri));
    if (response.statusCode != 200) {
      throw AudioEngineException(
        "Could not download $name (the server answered "
        "${response.statusCode}). The stream may have expired: try playing "
        "it again.",
        kind: AudioEngineErrorKind.download,
      );
    }

    final total = response.contentLength ?? 0;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      builder.add(chunk);
      if (total > 0) onProgress?.call((builder.length / total).clamp(0.0, 1.0));
    }
    if (builder.isEmpty) {
      throw AudioEngineException(
        "Could not download $name (the server sent no audio).",
        kind: AudioEngineErrorKind.download,
      );
    }
    return builder.takeBytes();
  } on http.ClientException catch (error) {
    throw AudioEngineException(
      "Could not download $name (${error.message}). Check your internet "
      "connection and try again.",
      cause: error,
      kind: AudioEngineErrorKind.download,
    );
  }
}
