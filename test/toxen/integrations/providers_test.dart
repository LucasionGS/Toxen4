import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/integrations/providers/provider.dart";
import "package:toxen/toxen/integrations/providers/provider_manager.dart";
import "package:toxen/toxen/integrations/providers/provider_proxy.dart";
import "package:toxen/toxen/integrations/providers/soundcloud_provider.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

const _clientId = "abcdefghijklmnopqrstuvwxyz012345";
const _server = "https://toxen.test/api";

// Shaped like api-v2.soundcloud.com/search/tracks, written by hand.
const _searchJson = {
  "collection": [
    {
      "id": 1001,
      "title": "First Light",
      "duration": 215000,
      "permalink_url": "https://soundcloud.com/some-artist/first-light",
      "artwork_url": "https://i1.sndcdn.com/artworks-abc-large.jpg",
      "user": {"username": "Some Artist"},
    },
    {"id": 1002, "title": "", "user": <String, Object?>{}},
    {"title": "No id"},
    {"id": 1003, "title": "Bare"},
  ],
};

const _trackJson = {
  "id": 1001,
  "title": "First Light",
  "permalink_url": "https://soundcloud.com/some-artist/first-light",
  "stream_url": "https://api.soundcloud.test/tracks/1001/stream",
  "media": {
    "transcodings": [
      {
        "url": "https://api-v2.soundcloud.com/media/hls/1001",
        "preset": "mp3_0_0",
        "format": {"protocol": "hls", "mime_type": "audio/mpeg"},
      },
      {
        "url": "https://api-v2.soundcloud.com/media/opus/1001",
        "preset": "opus_0_0",
        "format": {"protocol": "progressive", "mime_type": "audio/ogg"},
      },
      {
        "url": "https://api-v2.soundcloud.com/media/mp3/1001",
        "preset": "mp3_0_0",
        "format": {"protocol": "progressive", "mime_type": "audio/mpeg"},
      },
    ],
  },
};

const _result = ProviderSearchResult(
  providerId: "soundcloud",
  trackId: "1001",
  title: "First Light",
  artist: "Some Artist",
  url: "https://soundcloud.com/some-artist/first-light",
  artworkUrl: "https://i1.sndcdn.com/artworks-abc-t500x500.jpg",
  duration: Duration(milliseconds: 215000),
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {"content-type": "application/json"},
);

Matcher _throwsMessage(String message) =>
    throwsA(isA<ToxenException>().having((e) => e.message, "message", message));

void main() {
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request request) handler;
  String? token;

  SoundcloudProvider provider({bool proxy = false}) {
    final client = MockClient((request) {
      requests.add(request);
      return handler(request);
    });
    return SoundcloudProvider(
      client: client,
      proxy: ProviderProxy(
        readServer: () => _server,
        readToken: () => token,
        client: client,
      ),
      useProxy: proxy,
      persist: () async {},
    );
  }

  void setClientId() => Settings.set(SettingKeys.providers, {
    "soundcloud": {
      "options": {"clientId": _clientId},
    },
  });

  setUp(() {
    requests = [];
    token = null;
    handler = (request) async =>
        http.Response("unexpected ${request.url}", 500);
    Settings.set(SettingKeys.providers, <String, Object?>{});
  });

  group("settings", () {
    test("enabling keeps the other options in Toxen3's shape", () async {
      final soundcloud = provider();
      expect(soundcloud.isEnabled(), isFalse);
      await soundcloud.setOption("clientId", "x");
      await soundcloud.setEnabled(true);
      expect(Settings.get(SettingKeys.providers), {
        "soundcloud": {
          "options": {"clientId": "x"},
          "enabled": true,
        },
      });
      expect(soundcloud.isEnabled(), isTrue);
    });

    test("a provider without sign-in is always authenticated", () {
      expect(provider().isAuthenticated(), isTrue);
    });
  });

  group("client id", () {
    test("is scraped from the page's scripts and saved", () async {
      handler = (request) async {
        final url = request.url.toString();
        if (url == "https://soundcloud.com/") {
          return http.Response(
            '<script crossorigin src="https://a-v2.sndcdn.com/old.js"></script>'
            '<script src="/assets/app.js"></script>',
            200,
          );
        }
        if (url.endsWith("/assets/app.js")) {
          return http.Response('x={client_id:"$_clientId"};', 200);
        }
        return http.Response("", 404);
      };
      final soundcloud = provider();
      expect(await soundcloud.getClientId(), _clientId);
      expect(soundcloud.getOption("clientId"), _clientId);
      requests.clear();
      expect(await soundcloud.getClientId(), _clientId);
      expect(requests, isEmpty, reason: "the saved ID is reused");
    });

    test("only fetches HTTPS scripts on SoundCloud's own hosts", () async {
      handler = (request) async {
        final url = request.url.toString();
        if (url == "https://soundcloud.com/") {
          return http.Response(
            '<script src="http://a-v2.sndcdn.com/plain.js"></script>'
            '<script src="https://other.example.test/a.js"></script>'
            '<script src="https://sndcdn.com.example.test/b.js"></script>'
            '<script src="//a-v2.sndcdn.com/c.js"></script>',
            200,
          );
        }
        return http.Response('client_id="$_clientId"', 200);
      };
      expect(await provider().getClientId(), _clientId);
      final fetched = requests.map((request) => request.url.toString());
      expect(fetched, [
        "https://soundcloud.com/",
        "https://a-v2.sndcdn.com/c.js",
      ]);
    });

    test("is found in a query string too", () async {
      handler = (request) async => request.url.path == "/"
          ? http.Response(
              '<script src="https://a-v2.sndcdn.com/a.js"></script>',
              200,
            )
          : http.Response("fetch('/x?client_id=$_clientId&y=1')", 200);
      expect(await provider().getClientId(), _clientId);
    });

    test("fails with advice, and a later try can succeed", () async {
      handler = (request) async => http.Response("<html></html>", 200);
      final soundcloud = provider();
      await expectLater(
        soundcloud.getClientId(),
        _throwsMessage(
          "SoundCloud requires a client ID. Add one in the integration "
          "settings.",
        ),
      );
      handler = (request) async => request.url.path == "/"
          ? http.Response('<script src="/a.js"></script>', 200)
          : http.Response('client_id="$_clientId"', 200);
      expect(await soundcloud.getClientId(), _clientId);
    });

    test("comes from the server on web", () async {
      token = "tok";
      handler = (request) async => _json({"clientId": _clientId});
      final soundcloud = provider(proxy: true);
      expect(await soundcloud.getClientId(), _clientId);
      expect(
        requests.single.url.toString(),
        "$_server/providers/soundcloud/client-id",
      );
      expect(requests.single.headers["Authorization"], "Bearer tok");
    });
  });

  group("search", () {
    setUp(setClientId);

    test("asks api-v2 for 20 tracks and maps them", () async {
      handler = (request) async => _json(_searchJson);
      final results = await provider().search("first light");
      final url = requests.single.url;
      expect(url.origin, "https://api-v2.soundcloud.com");
      expect(url.path, "/search/tracks");
      expect(url.queryParameters, {
        "q": "first light",
        "client_id": _clientId,
        "limit": "20",
        "app_locale": "en",
      });
      expect(results.map((r) => r.trackId), ["1001", "1003"]);
      final first = results.first;
      expect(first.providerId, "soundcloud");
      expect(first.title, "First Light");
      expect(first.artist, "Some Artist");
      expect(first.duration, const Duration(milliseconds: 215000));
      expect(first.url, "https://soundcloud.com/some-artist/first-light");
      expect(
        first.artworkUrl,
        "https://i1.sndcdn.com/artworks-abc-t500x500.jpg",
      );
      expect(results.last.artist, "Unknown Artist");
      expect(results.last.artworkUrl, isNull);
    });

    test("names the status when SoundCloud refuses", () async {
      handler = (request) async => http.Response("", 401);
      await expectLater(
        provider().search("x"),
        _throwsMessage("SoundCloud search failed (401)."),
      );
    });

    test(
      "goes through the server on web, artwork carrying the token",
      () async {
        token = "tok";
        handler = (request) async => _json(_searchJson);
        final results = await provider(proxy: true).search("first light");
        final url = requests.single.url;
        expect(
          url.toString().startsWith(
            "$_server/providers/soundcloud/search/tracks?",
          ),
          isTrue,
        );
        expect(url.queryParameters["q"], "first light");
        expect(requests.single.headers["Authorization"], "Bearer tok");
        final artwork = Uri.parse(results.first.artworkUrl!);
        expect(artwork.path, "/api/providers/soundcloud/artwork");
        expect(artwork.queryParameters, {
          "url": "https://i1.sndcdn.com/artworks-abc-t500x500.jpg",
          "token": "tok",
        });
      },
    );

    test("shows the server's own error text on web", () async {
      handler = (request) async => _json({"error": "Too many requests."}, 429);
      await expectLater(
        provider(proxy: true).search("x"),
        _throwsMessage("Too many requests."),
      );
    });
  });

  group("audio source", () {
    setUp(setClientId);

    test("resolves the progressive mp3 transcoding", () async {
      handler = (request) async {
        if (request.url.path == "/tracks/1001") return _json(_trackJson);
        if (request.url.path == "/media/mp3/1001") {
          return _json({"url": "https://cf-media.test/1001.mp3?sig=abc"});
        }
        return http.Response("", 404);
      };
      final source = await provider().getAudioSource({
        "id": "soundcloud",
        "trackId": "1001",
      });
      expect(source.url, "https://cf-media.test/1001.mp3?sig=abc");
      expect(source.crossOriginAnonymous, isTrue);
      expect(requests.last.url.queryParameters["client_id"], _clientId);
    });

    test("resolves a song that only has a page URL", () async {
      handler = (request) async {
        if (request.url.path == "/resolve") {
          expect(
            request.url.queryParameters["url"],
            "https://soundcloud.com/a/b",
          );
          return _json({..._trackJson, "media": null});
        }
        return http.Response("", 404);
      };
      final source = await provider().getAudioSource({
        "id": "soundcloud",
        "url": "https://soundcloud.com/a/b",
      });
      expect(
        source.url,
        "https://api.soundcloud.test/tracks/1001/stream?client_id=$_clientId",
      );
    });

    test("says so when a track has no stream or no reference", () async {
      handler = (request) async => _json({"id": 5});
      await expectLater(
        provider().getAudioSource({"id": "soundcloud", "trackId": "5"}),
        _throwsMessage(
          "This SoundCloud track does not expose a direct stream.",
        ),
      );
      await expectLater(
        provider().getAudioSource({"id": "soundcloud"}),
        _throwsMessage("SoundCloud track information is missing."),
      );
    });

    test("is a server stream URL carrying the token on web", () async {
      token = "tok";
      handler = (request) async => _json(_trackJson);
      final source = await provider(proxy: true)
          .getAudioSource({"id": "soundcloud", "trackId": "1001"});
      final url = Uri.parse(source.url);
      expect(url.path, "/api/providers/soundcloud/stream");
      expect(url.queryParameters, {
        "track_id": "1001",
        "client_id": _clientId,
        "token": "tok",
      });
    });
  });

  group("adding songs", () {
    late Directory temp;

    setUp(() async {
      temp = Directory.systemTemp.createTempSync("toxen_provider_test");
      final library = p.join(temp.path, "library");
      Directory(library).createSync();
      await SongLibrary.load(LocalSongStorage(library));
      Settings.set(SettingKeys.providers, {
        "soundcloud": {
          "enabled": true,
          "options": {"clientId": _clientId},
        },
      });
    });

    tearDown(() => temp.deleteSync(recursive: true));

    ProviderManager manager(http.Client client) => ProviderManager(
      providers: [
        SoundcloudProvider(
          client: client,
          proxy: ProviderProxy(
            readServer: () => _server,
            readToken: () => null,
            client: client,
          ),
          useProxy: false,
          persist: () async {},
        ),
      ],
      client: client,
    );

    test("makes a media-less song with the reference and artwork", () async {
      final songs = manager(
        MockClient((request) async => http.Response.bytes([1, 2, 3], 200)),
      );

      final song = await songs.addSongFromSearchResult("soundcloud", _result);

      expect(song.displayName, "Some Artist - First Light");
      expect(song.source, "SoundCloud");
      expect(song.paths.media, isNull);
      expect(song.paths.background, "provider-artwork.jpg");
      expect(songs.isProviderSong(song), isTrue);
      expect(SongLibrary.getSong(song.uid), isNotNull);
      final folder = p.join(temp.path, "library", "Some Artist - First Light");
      expect(File(p.join(folder, "provider-artwork.jpg")).readAsBytesSync(), [
        1,
        2,
        3,
      ]);
      final info = jsonDecode(
        File(p.join(folder, "info.json")).readAsStringSync(),
      ) as Map;
      expect(info["provider"], {
        "id": "soundcloud",
        "trackId": "1001",
        "url": "https://soundcloud.com/some-artist/first-light",
        "title": "First Light",
        "artist": "Some Artist",
        "artworkUrl": "https://i1.sndcdn.com/artworks-abc-t500x500.jpg",
        "duration": 215000,
      });
      expect(info["duration"], 215000);
    });

    test("a failed artwork download still adds the song", () async {
      final songs = manager(
        MockClient((request) async => http.Response("", 404)),
      );
      final song = await songs.addSongFromSearchResult("soundcloud", _result);
      expect(song.paths.background, isNull);
      expect(SongLibrary.songs, hasLength(1));
    });

    test("refuses a disabled or unknown provider", () async {
      Settings.set(SettingKeys.providers, <String, Object?>{});
      final songs = manager(
        MockClient((request) async => http.Response("", 404)),
      );
      await expectLater(
        songs.addSongFromSearchResult("soundcloud", _result),
        _throwsMessage("SoundCloud integration is disabled."),
      );
      await expectLater(
        songs.addSongFromSearchResult("nope", _result),
        _throwsMessage("Unknown provider: nope."),
      );
      expect(SongLibrary.songs, isEmpty);
    });
  });
}
