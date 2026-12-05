/// Not available on the web, which has no files to stream into: callers
/// buffer there instead.
Future<String> writeStreamVerified(
  String target,
  Stream<List<int>> data, {
  required String sha256,
  required String tempPath,
}) {
  throw UnsupportedError("Streaming into a file needs dart:io.");
}
