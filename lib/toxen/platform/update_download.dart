import "dart:async";
import "dart:io";

import "package:crypto/crypto.dart";

import "../toxen_exception.dart";

/// Downloads [url] into [file] and hashes it while writing. Returns the
/// lower-case hex SHA-256 of the bytes. [onProgress] gets the bytes received
/// and the total when the server says it. The connection and each chunk may
/// take [timeout].
///
/// Used by every `UpdatePlatform` that runs on `dart:io`. A failed download
/// deletes the partial [file] and throws a [ToxenException].
Future<String> downloadUpdateFile(
  Uri url,
  File file, {
  void Function(int received, int? total)? onProgress,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  final digest = _DigestSink();
  final hasher = sha256.startChunkedConversion(digest);
  final sink = file.openWrite();
  try {
    final request = await client.getUrl(url).timeout(timeout);
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw ToxenException(
        "The update download answered with status ${response.statusCode}. "
        "Try again later.",
      );
    }
    final total = response.contentLength < 0 ? null : response.contentLength;
    var received = 0;
    await for (final chunk in response.timeout(timeout)) {
      hasher.add(chunk);
      sink.add(chunk);
      received += chunk.length;
      onProgress?.call(received, total);
    }
    hasher.close();
    await sink.close();
    return digest.value.toString();
  } on Object catch (error) {
    await sink.close().catchError((_) {});
    await file.delete().catchError((_) => file);
    if (error is ToxenException) rethrow;
    throw ToxenException(
      "Couldn't download the update ($error). Check your connection and "
      "try again.",
      cause: error,
    );
  } finally {
    client.close(force: true);
  }
}

/// Keeps the one [Digest] a chunked hash conversion produces.
final class _DigestSink implements Sink<Digest> {
  late final Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
