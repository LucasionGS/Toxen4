import "dart:async";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:toxen/toxen/audio/audio_download.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/integrations/providers/provider.dart";
import "package:toxen/toxen/integrations/providers/provider_manager.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/statistics.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../fakes/fake_audio_engine.dart";

class _FakeProvider extends Provider {
  _FakeProvider() : super(persist: () async {});

  bool enabled = true;
  ToxenException? failure;
  String url = "https://stream.example/track.mp3?token=secret";
  final references = <Map<String, Object?>>[];

  @override
  String get id => "fake";

  @override
  String get displayName => "Fake";

  @override
  bool isEnabled() => enabled;

  @override
  Future<List<ProviderSearchResult>> search(String query) async => const [];

  @override
  Future<ProviderAudioSource> getAudioSource(
    Map<String, Object?> reference,
  ) async {
    references.add(reference);
    final failure = this.failure;
    if (failure != null) throw failure;
    return ProviderAudioSource(url);
  }
}

Song _providerSong({String providerId = "fake"}) => Song(uid: "providersong1")
  ..artist = "Some Artist"
  ..title = "First Light"
  ..duration = const Duration(minutes: 3)
  ..provider = {"id": providerId, "trackId": "42"};

void main() {
  late _FakeProvider provider;
  late FakeAudioEngine engine;
  late MusicPlayerController player;
  late List<String> errors;

  setUp(() async {
    provider = _FakeProvider();
    engine = FakeAudioEngine();
    player = MusicPlayerController(
      engine: engine,
      mediaTools: const NoMediaTools(),
      providers: ProviderManager(
        providers: [provider],
        client: MockClient((request) async => throw StateError("no network")),
        readStorage: () => null,
        readUids: () => {},
        isLoggedIn: () => false,
      ),
    );
    await player.init();
    errors = [];
    player.events.error.listen(errors.add);
  });

  tearDown(() => player.dispose());

  group("provider songs", () {
    test("play from the stream URL the provider resolves", () async {
      final started = Statistics.songsPlayed;
      final song = _providerSong();

      await player.playSong(song);

      expect(errors, isEmpty);
      expect(provider.references.single["trackId"], "42");
      final source = engine.loaded.single as UrlAudioSource;
      expect(source.url, provider.url);
      expect(source.label, "Some Artist - First Light");
      expect(source.label, isNot(contains("secret")));
      expect(player.current, same(song));
      expect(player.isPlaying, isTrue);
      expect(player.duration, const Duration(minutes: 3));
      expect(Statistics.songsPlayed, started + 1);
      expect(player.transcodeProgress, isNull);
    });

    test("report the download in the buffering progress", () async {
      final progress = <double?>[];
      player.addListener(() => progress.add(player.transcodeProgress));
      engine.onLoad = (source) {
        (source as UrlAudioSource).onProgress!(0.5);
        expect(player.transcodeProgress, 0.5);
      };

      await player.playSong(_providerSong());

      expect(progress, containsAllInOrder([0, 0.5, null]));
      expect(errors, isEmpty);
    });

    test("show the provider's error and play nothing", () async {
      provider.failure = const ToxenException("SoundCloud is unreachable.");

      await player.playSong(_providerSong());
      await pumpEventQueue();

      expect(errors, ["SoundCloud is unreachable."]);
      expect(engine.loaded, isEmpty);
      expect(player.current, isNull);
      expect(player.transcodeProgress, isNull);
    });

    test("explain a switched off provider and an unknown one", () async {
      provider.enabled = false;
      await player.playSong(_providerSong());
      await player.playSong(_providerSong(providerId: "gone"));
      await pumpEventQueue();

      expect(errors, [
        "Fake integration is disabled.",
        "Unknown song provider: gone.",
      ]);
      expect(engine.loaded, isEmpty);
    });

    test("show the engine's download error", () async {
      engine.onLoad = (_) => throw const AudioEngineException(
        "Could not download Some Artist - First Light (the server answered "
        "403).",
        kind: AudioEngineErrorKind.download,
      );

      await player.playSong(_providerSong());
      await pumpEventQueue();

      expect(errors.single, contains("403"));
      expect(player.current, isNull);
    });

    test("a song with neither media nor provider still has no media", () async {
      await player.playSong(Song(uid: "emptysong00001")..title = "Empty");
      await pumpEventQueue();

      expect(errors.single, contains("has no media file"));
    });

    test("a newer play frees the stream a superseded one loaded", () async {
      final gate = Completer<void>();
      engine.onLoad = (_) => gate.future;
      final first = player.playSong(_providerSong());
      await pumpEventQueue();
      engine.onLoad = null;

      final second = Song(uid: "providersong2")
        ..title = "Second"
        ..duration = const Duration(minutes: 2)
        ..provider = {"id": "fake", "trackId": "43"};
      await player.playSong(second);
      gate.complete();
      await first;

      expect(player.current, same(second));
      expect(engine.unloaded, hasLength(1));
      expect(errors, isEmpty);
    });
  });

  group("A song whose media a sync replaced (PB-24)", () {
    setUp(() => player.repeat = true);
    tearDown(() => player.repeat = false);

    test("loads the new media when it repeats", () async {
      await player.playSong(_providerSong());
      final first = engine.current;
      player.markMediaChanged("providersong1");

      engine.end();
      await pumpEventQueue();

      expect(engine.loaded, hasLength(2));
      expect(engine.current, isNot(same(first)));
      expect(engine.unloaded, [same(first)]);
      expect(engine.isPlaying, isTrue);
      expect(errors, isEmpty);
    });

    test(
      "restarts the old track without a change, and only once after one",
      () async {
        await player.playSong(_providerSong());
        engine.end();
        await pumpEventQueue();
        expect(engine.loaded, hasLength(1));
        expect(engine.isPlaying, isTrue);

        player.markMediaChanged("providersong1");
        engine.end();
        await pumpEventQueue();
        engine.end();
        await pumpEventQueue();
        expect(engine.loaded, hasLength(2));
      },
    );

    test("ignores a mark for a song that isn't playing", () async {
      await player.playSong(_providerSong());
      player.markMediaChanged("othersong");
      engine.end();
      await pumpEventQueue();
      expect(engine.loaded, hasLength(1));
    });
  });

  group("fetchAudioBytes", () {
    http.StreamedResponse reply(List<List<int>> chunks, {int status = 200}) =>
        http.StreamedResponse(
          Stream.fromIterable(chunks.map(Uint8List.fromList)),
          status,
          contentLength: chunks.fold<int>(0, (sum, c) => sum + c.length),
        );

    test("collects the body and reports progress", () async {
      final client = _StreamClient(
        (_) => reply([
          [1, 2],
          [3, 4],
        ]),
      );
      final progress = <double>[];

      final bytes = await fetchAudioBytes(
        client,
        "https://stream.example/a",
        name: "Track",
        onProgress: progress.add,
      );

      expect(bytes, [1, 2, 3, 4]);
      expect(progress, [0.5, 1]);
    });

    test("fails on an error status without leaking the URL", () async {
      final client = _StreamClient((_) => reply([[]], status: 403));

      await expectLater(
        fetchAudioBytes(client, "https://stream.example/a?t=secret", name: "T"),
        throwsA(
          isA<AudioEngineException>()
              .having((e) => e.kind, "kind", AudioEngineErrorKind.download)
              .having((e) => e.message, "message", contains("403"))
              .having((e) => e.message, "message", isNot(contains("secret"))),
        ),
      );
    });

    test("fails on an empty body and on a network error", () async {
      await expectLater(
        fetchAudioBytes(
          _StreamClient((_) => reply([])),
          "https://stream.example/a",
          name: "T",
        ),
        throwsA(isA<AudioEngineException>()),
      );
      await expectLater(
        fetchAudioBytes(
          _StreamClient((_) => throw http.ClientException("offline")),
          "https://stream.example/a",
          name: "T",
        ),
        throwsA(
          isA<AudioEngineException>().having(
            (e) => e.message,
            "message",
            contains("offline"),
          ),
        ),
      );
    });
  });
}

class _StreamClient extends http.BaseClient {
  _StreamClient(this._handler);

  final http.StreamedResponse Function(http.BaseRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      _handler(request);
}
