import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/media_formats.dart";

void main() {
  group("extensionOf", () {
    test("lower-cases and keeps the dot", () {
      expect(extensionOf("Artist - Title.MP3"), ".mp3");
      expect(extensionOf("folder/LYRICS.SRT"), ".srt");
    });

    test("no extension gives an empty string", () {
      expect(extensionOf("README"), "");
      expect(extensionOf("folder.d/file"), "");
      expect(extensionOf(r"folder.d\file"), "");
    });

    test("a dot file has no extension", () {
      expect(extensionOf(".toxen"), "");
      expect(extensionOf("song/.hidden"), "");
    });
  });

  group("MediaKind", () {
    test("media is checked before images, so .webm is media", () {
      expect(MediaKind.of("clip.webm"), MediaKind.audio);
      expect(MediaKind.of("clip.mkv"), MediaKind.video);
      expect(MediaKind.of("song.WMA"), MediaKind.audio);
      expect(MediaKind.of("cover.jpg"), MediaKind.image);
      expect(MediaKind.of("lyrics.lrc"), MediaKind.subtitles);
      expect(MediaKind.of("story.tsb"), MediaKind.storyboard);
      expect(MediaKind.of("notes.txt"), MediaKind.other);
    });

    test("isMedia", () {
      expect(MediaKind.audio.isMedia, isTrue);
      expect(MediaKind.video.isMedia, isTrue);
      expect(MediaKind.image.isMedia, isFalse);
    });
  });

  group("MediaPlaybackRoute", () {
    MediaPlaybackRoute route(String path, {bool canTranscode = true}) =>
        MediaPlaybackRoute.of(path, canTranscode: canTranscode);

    test("soloud's own decoders play natively everywhere", () {
      for (final ext in [".mp3", ".flac", ".ogg", ".wav", ".opus"]) {
        expect(route("a$ext", canTranscode: false), MediaPlaybackRoute.native);
      }
    });

    test("platform decoders play AAC, M4A and MP4 natively", () {
      for (final ext in [".aac", ".M4A", ".mp4"]) {
        expect(route("a$ext", canTranscode: false), MediaPlaybackRoute.native);
      }
    });

    test("formats soloud can't load are transcoded on desktop", () {
      for (final ext in [".webm", ".mka", ".aiff", ".wma", ".mkv", ".au"]) {
        expect(route("a$ext"), MediaPlaybackRoute.transcode, reason: ext);
      }
    });

    test("without ffmpeg they are unsupported", () {
      for (final ext in [".webm", ".wma", ".mov"]) {
        expect(
          route("a$ext", canTranscode: false),
          MediaPlaybackRoute.unsupported,
          reason: ext,
        );
      }
    });

    test("files that aren't media are unsupported", () {
      expect(route("cover.png"), MediaPlaybackRoute.unsupported);
      expect(route("song"), MediaPlaybackRoute.unsupported);
    });
  });
}
