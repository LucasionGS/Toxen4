/// Something the video player can open (`PB-16`, `BG-07`): a file path on
/// native, a `blob:` URL on the web.
///
/// Whoever gets a source owns it and calls [release] once the player is done
/// with it; on the web that revokes the `blob:` URL so the browser can free
/// the file.
final class VideoSource {
  /// Creates a source for [location]. [onRelease] runs once, on the first
  /// [release].
  VideoSource(this.location, {this._onRelease});

  /// The path or URL the player opens.
  final String location;

  void Function()? _onRelease;

  /// Frees what the source holds. Later calls do nothing.
  void release() {
    final onRelease = _onRelease;
    _onRelease = null;
    onRelease?.call();
  }

  @override
  String toString() => "VideoSource($location)";
}
