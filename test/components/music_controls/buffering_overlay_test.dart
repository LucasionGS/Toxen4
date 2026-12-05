import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/music_controls/buffering_overlay.dart";
import "package:toxen/components/shell/shell_controller.dart";
import "package:toxen/toxen/storage/cloud_song_storage.dart";

CloudDownload _download(String relPath) =>
    (uid: "song", relPath: relPath, received: 10, total: 100);

void main() {
  late ValueNotifier<CloudDownload?> downloads;
  late ShellController shell;

  setUp(() {
    downloads = ValueNotifier<CloudDownload?>(null);
    shell = ShellController();
  });

  tearDown(() {
    downloads.dispose();
    shell.dispose();
  });

  test("shows Buffering while audio or video downloads, then hides", () {
    final overlay = BufferingOverlay(downloads: downloads, shell: shell);
    expect(shell.loading.value, isNull);

    downloads.value = _download("song.mp3");
    expect(shell.loading.value?.message, "Buffering...");
    expect(shell.loading.value?.showLogo, isTrue);

    downloads.value = null;
    expect(shell.loading.value, isNull);

    downloads.value = _download("clip.mp4");
    expect(shell.loading.value?.message, "Buffering...");

    overlay.dispose();
    expect(shell.loading.value, isNull);
  });

  test("ignores images, subtitles and storyboards", () {
    final overlay = BufferingOverlay(downloads: downloads, shell: shell);
    for (final path in ["bg.jpg", "subs.srt", "board.tsb"]) {
      downloads.value = _download(path);
      expect(shell.loading.value, isNull, reason: path);
    }
    overlay.dispose();
  });

  test("never replaces or hides another loading state", () {
    final overlay = BufferingOverlay(downloads: downloads, shell: shell);
    const library = ShellLoading.library(done: 1, total: 4);
    shell.showLoading(library);

    downloads.value = _download("song.mp3");
    expect(shell.loading.value, same(library));
    downloads.value = null;
    expect(shell.loading.value, same(library));

    overlay.dispose();
    expect(shell.loading.value, same(library));
  });
}
