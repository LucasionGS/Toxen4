import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/desktop_window_controller.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";

// The controller isn't initialised here, so it only keeps its own state and
// never touches a native window.
void main() {
  late DesktopWindowController window;

  setUp(() => window = DesktopWindowController());
  tearDown(() => window.dispose());

  test("starts in a normal window", () {
    expect(window.isAvailable, isTrue);
    expect(window.isFullscreen, isFalse);
    expect(window.isMiniplayer, isFalse);
    expect(window.isMaximized, isFalse);
  });

  test("toggles the mini-player and tells its listeners", () async {
    var notified = 0;
    window.addListener(() => notified++);
    await window.toggleMiniplayer();
    expect(window.isMiniplayer, isTrue);
    await window.toggleMiniplayer();
    expect(window.isMiniplayer, isFalse);
    expect(notified, 2);
  });

  test("fullscreen leaves the mini-player", () async {
    await window.toggleMiniplayer();
    await window.toggleFullscreen();
    expect(window.isFullscreen, isTrue);
    expect(window.isMiniplayer, isFalse);
  });

  test("the mini-player leaves fullscreen", () async {
    await window.toggleFullscreen();
    await window.toggleMiniplayer();
    expect(window.isMiniplayer, isTrue);
    expect(window.isFullscreen, isFalse);
  });

  test("maximizing does nothing in the mini-player or fullscreen", () async {
    await window.toggleMiniplayer();
    await window.toggleMaximize();
    expect(window.isMaximized, isFalse);
    await window.toggleFullscreen();
    await window.toggleMaximize();
    expect(window.isMaximized, isFalse);
  });

  test("toggles maximize in a normal window", () async {
    await window.toggleMaximize();
    expect(window.isMaximized, isTrue);
    await window.toggleMaximize();
    expect(window.isMaximized, isFalse);
  });

  test("saving the size without a native window does nothing", () async {
    await window.saveSize();
  });

  test("the mini-player is 300 by 168", () {
    expect(DesktopWindowController.miniplayerSize.width, 300);
    expect(DesktopWindowController.miniplayerSize.height, 168);
  });

  group("PickFileKind", () {
    test("any has no filter", () {
      expect(PickFileKind.any.extensions, isNull);
    });

    test("filters use bare lower-case extensions", () {
      expect(PickFileKind.subtitles.extensions, containsAll(["srt", "tst"]));
      expect(PickFileKind.images.extensions, contains("png"));
      expect(PickFileKind.media.extensions, containsAll(["mp3", "mp4"]));
      for (final kind in PickFileKind.values) {
        for (final extension in kind.extensions ?? const <String>[]) {
          expect(extension, isNot(startsWith(".")));
          expect(extension, extension.toLowerCase());
        }
      }
    });
  });
}
