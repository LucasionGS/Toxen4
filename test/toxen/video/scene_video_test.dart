import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/backgrounds.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/video/scene_video.dart";

void main() {
  Song song(String media) => Song.fromJson({
    "uid": "abc",
    "paths": {"dirname": "Song", "media": media},
  });

  test("video files", () {
    expect(isVideoPath("clip.MP4"), isTrue);
    expect(isVideoPath("clip.mkv"), isTrue);
    expect(isVideoPath("clip.webm"), isTrue);
    expect(isVideoPath("song.mp3"), isFalse);
    expect(isVideoPath("bg.png"), isFalse);
  });

  test("a video song shows its own picture", () {
    final video = sceneVideo(
      song: song("clip.mp4"),
      candidates: [SongBackgroundSource(song("clip.mp4"), "bg.webm")],
    );
    expect(video, isA<SongVideo>());
    expect((video! as SongVideo).relPath, "clip.mp4");
  });

  test("a .webm background plays as video (BG-08)", () {
    final audio = song("song.mp3");
    final video = sceneVideo(
      song: audio,
      candidates: [
        SongBackgroundSource(audio, "bg.webm"),
        const BuiltInBackgroundSource(),
      ],
    );
    expect(video, isA<BackgroundVideo>());
    expect(video!.key, startsWith("background:song:abc:"));
  });

  test("an image background has no video", () {
    final audio = song("song.mp3");
    expect(
      sceneVideo(
        song: audio,
        candidates: [
          SongBackgroundSource(audio, "bg.png"),
          const DefaultBackgroundSource("/backgrounds/loop.webm"),
        ],
      ),
      isNull,
    );
    expect(sceneVideo(), isNull);
    expect(
      isVideoBackground(const DefaultBackgroundSource("/x/loop.webm")),
      isTrue,
    );
  });
}
