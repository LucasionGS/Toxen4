import "package:web/web.dart" as web;

/// A browser `Blob` (usually a picked or dropped `File`) handed through
/// shared code as an opaque object, for [OpfsTree.writeBlob]. Shared code
/// can't name JS types, so `SongWriteData.webFile` carries this wrapper.
final class OpfsBlob {
  /// Wraps [blob].
  const OpfsBlob(this.blob);

  /// The browser's `Blob`.
  final web.Blob blob;

  /// Size in bytes.
  int get sizeBytes => blob.size;
}
