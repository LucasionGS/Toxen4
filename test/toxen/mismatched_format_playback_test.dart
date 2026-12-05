import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";

import "../fakes/fake_audio_engine.dart";

/// A storage like the cloud's: no location of its own, the media played from
/// a cached download.
class _CachedStorage implements SongStorage {
  static const cachedPath = "/cache/cloud/SONGUID/0123456789abcdef/sha.mp3";

  @override
  String? fileLocation(Song song, [String? relPath]) => null;

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) async =>
      const AudioSource.file(cachedPath);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Decodes like the mobile tools: no ffmpeg, but playback decoding.
class _DecodingTools implements MediaTools {
  final decoded = <String>[];
  final released = <TranscodedMedia>[];

  @override
  bool get canTranscode => false;

  @override
  bool get canDecodeForPlayback => true;

  @override
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  }) async {
    decoded.add(inputPath);
    return TranscodedMedia(sourcePath: inputPath, path: "/tmp/decoded.wav");
  }

  @override
  Future<void> release(TranscodedMedia media) async => released.add(media);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Song _cloudSong() => Song(uid: "SONGUID")
  ..artist = "Some Artist"
  ..title = "Mislabelled"
  ..duration = const Duration(minutes: 3)
  ..paths.media = "audio.mp3"
  ..storage = _CachedStorage();

/// Fails every load of the cached `.mp3`, as soloud does for WebM inside.
void _failMislabelled(FakeAudioEngine engine) {
  engine.onLoad = (source) {
    if (source case FileAudioSource(path: _CachedStorage.cachedPath)) {
      throw const AudioEngineException(
        "Could not load audio.mp3.",
        kind: AudioEngineErrorKind.undecodable,
      );
    }
  };
}

void main() {
  test("a cloud song in another format than its extension plays decoded "
      "from its cached download", () async {
    final engine = FakeAudioEngine();
    final tools = _DecodingTools();
    final player = MusicPlayerController(engine: engine, mediaTools: tools);
    await player.init();
    final errors = <String>[];
    player.events.error.listen(errors.add);
    _failMislabelled(engine);

    await player.playSong(_cloudSong());

    expect(errors, isEmpty);
    expect(tools.decoded, [_CachedStorage.cachedPath]);
    expect(engine.loaded.last, isA<FileAudioSource>());
    expect((engine.loaded.last as FileAudioSource).path, "/tmp/decoded.wav");
  });

  test("without a playback decoder the soloud error is shown", () async {
    final engine = FakeAudioEngine();
    final player = MusicPlayerController(
      engine: engine,
      mediaTools: const NoMediaTools(),
    );
    await player.init();
    final errors = <String>[];
    player.events.error.listen(errors.add);
    _failMislabelled(engine);

    await player.playSong(_cloudSong());
    await pumpEventQueue();

    expect(errors, ["Could not load audio.mp3."]);
    expect(engine.loaded, isEmpty);
  });
}
