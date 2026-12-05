import "package:flutter/foundation.dart";

import "../../toxen/media_formats.dart";
import "../../toxen/storage/cloud_song_storage.dart";
import "../shell/shell_controller.dart";

/// Shows "Buffering..." on the loading screen while a cloud song's audio or
/// video downloads into the cache (Toxen3 `MusicPlayerController.handleSeeking`,
/// `PB-17`). Cloud songs play from the cache, so the wait is the download.
///
/// Images, subtitles and storyboards download without the overlay, and
/// another loading state (such as the library progress) is never replaced or
/// hidden by it.
class BufferingOverlay {
  /// Follows [downloads] and drives the loading screen of [shell].
  BufferingOverlay({required this.downloads, required this.shell}) {
    downloads.addListener(_update);
    _update();
  }

  static const _buffering = ShellLoading.buffering();

  /// The download in progress, such as `CloudSongStorage.downloadProgress`.
  final ValueListenable<CloudDownload?> downloads;

  /// The shell whose loading screen shows the overlay.
  final ShellController shell;

  void _update() {
    final download = downloads.value;
    final kind = download == null ? null : MediaKind.of(download.relPath);
    final isMedia = kind == MediaKind.audio || kind == MediaKind.video;
    final current = shell.loading.value;
    if (isMedia) {
      if (current == null) shell.showLoading(_buffering);
    } else if (identical(current, _buffering)) {
      shell.hideLoading();
    }
  }

  /// Stops following the downloads and hides the overlay if it is shown.
  void dispose() {
    downloads.removeListener(_update);
    if (identical(shell.loading.value, _buffering)) shell.hideLoading();
  }
}
