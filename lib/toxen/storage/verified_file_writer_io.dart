import "dart:io";

import "package:crypto/crypto.dart" as crypto;

/// Streams [data] into [tempPath] while hashing it, then renames it to
/// [target] when its sha256 is [sha256]. Each chunk is written before the
/// next one is read, so a multi-GB stream never collects in memory. Returns
/// the actual sha256; on a mismatch or an error the temp file is deleted
/// and [target] is left alone. Errors (a `FileSystemException`, the
/// stream's own) are rethrown.
Future<String> writeStreamVerified(
  String target,
  Stream<List<int>> data, {
  required String sha256,
  required String tempPath,
}) async {
  final digest = _DigestSink();
  final hasher = crypto.sha256.startChunkedConversion(digest);
  await File(tempPath).parent.create(recursive: true);
  final file = await File(tempPath).open(mode: FileMode.write);
  try {
    await for (final chunk in data) {
      hasher.add(chunk);
      await file.writeFrom(chunk);
    }
    await file.flush();
  } catch (_) {
    await file.close().catchError((Object _) => file);
    await _deleteQuietly(tempPath);
    rethrow;
  }
  await file.close();
  hasher.close();
  final actual = digest.value.toString();
  if (actual != sha256) {
    await _deleteQuietly(tempPath);
    return actual;
  }
  try {
    await File(tempPath).rename(target);
  } catch (_) {
    await _deleteQuietly(tempPath);
    rethrow;
  }
  return actual;
}

Future<void> _deleteQuietly(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // Already gone, or never created
  }
}

final class _DigestSink implements Sink<crypto.Digest> {
  late crypto.Digest value;

  @override
  void add(crypto.Digest data) => value = data;

  @override
  void close() {}
}
