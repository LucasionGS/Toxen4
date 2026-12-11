import "dart:async";
import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart";
import "package:toxen/toxen/integrations/lyrics/lrclib_client.dart";
import "package:toxen/toxen/integrations/lyrics/lyrics_match.dart";
import "package:toxen/toxen/subtitles/lrc_parser.dart";
import "package:toxen/toxen/toxen_exception.dart";

// Shaped like the answers of lrclib.net/api/get and /api/search, shortened.
Map<String, Object?> _track(
  int id, {
  String title = "Neon Rain",
  String artist = "Aurora Drift",
  double duration = 200,
  bool synced = true,
  bool plain = true,
  bool instrumental = false,
}) => {
  "id": id,
  "name": title,
  "trackName": title,
  "artistName": artist,
  "albumName": "Night Signal",
  "duration": duration,
  "instrumental": instrumental,
  "plainLyrics": plain ? "Falling light\nFalling slow" : null,
  "syncedLyrics": synced
      ? "[ar:$artist]\n[00:12.50] Falling light\n[00:17.00] Falling slow\n"
      : null,
};

http.Response _json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {"content-type": "application/json"},
);

LrclibClient _client(
  Future<http.Response> Function(http.Request request) handler, {
  Duration timeout = const Duration(seconds: 5),
}) => LrclibClient(
  MockClient(handler),
  userAgent: "Toxen4/test",
  timeout: timeout,
);

void main() {
  group("find", () {
    test("an exact hit comes first and the search adds alternatives", () async {
      final requests = <http.Request>[];
      final client = _client((request) async {
        requests.add(request);
        if (request.url.path == "/api/get") return _json(_track(1));
        return _json([_track(2, duration: 230), _track(1)]);
      });
      final matches = await client.find(
        title: "Neon Rain",
        artist: "Aurora Drift",
        album: "Night Signal",
        duration: const Duration(milliseconds: 200400),
      );
      expect(matches.map((match) => match.id), [1, 2]);

      final get = requests.first;
      expect(get.url.path, "/api/get");
      expect(get.url.queryParameters, {
        "track_name": "Neon Rain",
        "artist_name": "Aurora Drift",
        "album_name": "Night Signal",
        "duration": "200",
      });
      expect(get.headers["User-Agent"], "Toxen4/test");
      expect(requests.last.url.path, "/api/search");
      expect(requests.last.url.queryParameters["track_name"], "Neon Rain");
    });

    test("a 404 on the exact lookup falls back to the search", () async {
      final client = _client((request) async {
        if (request.url.path == "/api/get") {
          return _json({"statusCode": 404, "name": "TrackNotFound"}, 404);
        }
        return _json([_track(7)]);
      });
      final matches = await client.find(title: "Neon Rain", artist: "Aurora");
      expect(matches.single.id, 7);
    });

    test("nothing found is an empty list", () async {
      final client = _client((request) async {
        if (request.url.path == "/api/get") return _json({}, 404);
        return _json([]);
      });
      expect(await client.find(title: "x", artist: "y"), isEmpty);
    });

    test("without an artist only the search runs", () async {
      final paths = <String>[];
      final client = _client((request) async {
        paths.add(request.url.path);
        return _json([_track(3)]);
      });
      await client.find(title: "Neon Rain");
      expect(paths, ["/api/search"]);
    });

    test("entries without an id or a name are skipped", () async {
      final client = _client((request) async {
        return _json([
          {"trackName": "No id"},
          "nonsense",
          _track(4),
        ]);
      });
      final matches = await client.find(title: "Neon Rain");
      expect(matches.map((match) => match.id), [4]);
    });
  });

  group("ranking", () {
    final synced = LyricsMatch.tryParse(_track(1, duration: 260))!;
    final syncedClose = LyricsMatch.tryParse(_track(2, duration: 201))!;
    final plain = LyricsMatch.tryParse(
      _track(3, duration: 200, synced: false),
    )!;
    final instrumental = LyricsMatch.tryParse(
      _track(4, synced: false, plain: false, instrumental: true),
    )!;
    final otherArtist = LyricsMatch.tryParse(
      _track(5, artist: "Someone Else", duration: 201),
    )!;

    test("synced before plain before none, then the closest length", () {
      final ranked = LrclibClient.rank([
        instrumental,
        plain,
        synced,
        syncedClose,
      ], duration: const Duration(seconds: 200));
      expect(ranked.map((match) => match.id), [2, 1, 3, 4]);
    });

    test("an exact title and artist wins a tie", () {
      final ranked = LrclibClient.rank(
        [otherArtist, syncedClose],
        title: "neon rain",
        artist: "Aurora Drift",
        duration: const Duration(seconds: 200),
      );
      expect(ranked.first.id, 2);
    });

    test("a combined artist name still counts as the artist", () {
      final combined = LyricsMatch.tryParse(
        _track(6, artist: "Aurora Drift, Aurora Drift", duration: 201),
      )!;
      final ranked = LrclibClient.rank(
        [otherArtist, combined],
        title: "Neon Rain",
        artist: "Aurora Drift",
        duration: const Duration(seconds: 200),
      );
      expect(ranked.first.id, 6);
    });

    test("equal matches keep the service's order", () {
      final ranked = LrclibClient.rank([otherArtist, syncedClose]);
      expect(ranked.map((match) => match.id), [5, 2]);
    });
  });

  group("search", () {
    test("sends the text as q", () async {
      Uri? seen;
      final client = _client((request) async {
        seen = request.url;
        return _json([_track(1)]);
      });
      final matches = await client.search("  neon rain  ");
      expect(seen?.queryParameters, {"q": "neon rain"});
      expect(matches, hasLength(1));
    });

    test("an empty query asks nothing", () async {
      final client = _client((request) async => throw StateError("asked"));
      expect(await client.search("   "), isEmpty);
    });
  });

  group("failures", () {
    test("malformed JSON", () async {
      final client = _client((request) async => http.Response("<html>", 200));
      await expectLater(
        client.find(title: "Neon Rain"),
        throwsA(isA<LyricsLookupException>()),
      );
    });

    test("a JSON object where a list is expected", () async {
      final client = _client((request) async => _json({"a": 1}));
      await expectLater(
        client.find(title: "Neon Rain"),
        throwsA(isA<LyricsLookupException>()),
      );
    });

    test("a 500 on the search", () async {
      final client = _client((request) async => _json({}, 500));
      await expectLater(
        client.find(title: "Neon Rain"),
        throwsA(
          isA<LyricsLookupException>().having(
            (error) => error.message,
            "message",
            contains("500"),
          ),
        ),
      );
    });

    test("a 500 on the exact lookup is not a miss", () async {
      final client = _client((request) async => _json({}, 500));
      await expectLater(
        client.find(title: "Neon Rain", artist: "Aurora Drift"),
        throwsA(isA<LyricsLookupException>()),
      );
    });

    test("a timeout", () async {
      final client = _client(
        (request) => Completer<http.Response>().future,
        timeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        client.find(title: "Neon Rain"),
        throwsA(
          isA<LyricsLookupException>().having(
            (error) => error.message,
            "message",
            contains("in time"),
          ),
        ),
      );
    });

    test("no connection", () async {
      final client = _client(
        (request) async => throw http.ClientException("offline"),
      );
      await expectLater(
        client.find(title: "Neon Rain"),
        throwsA(isA<LyricsLookupException>()),
      );
    });
  });

  test("the synced text parses with the app's LRC parser", () async {
    final client = _client((request) async => _json([_track(1)]));
    final match = (await client.find(title: "Neon Rain")).single;
    expect(match.hasSynced, isTrue);
    final track = parseLrc(match.syncedLyrics!);
    expect(track.cues.map((cue) => cue.text), [
      "Falling light",
      "Falling slow",
    ]);
    expect(track.cues.first.start, const Duration(milliseconds: 12500));
  });

  test("LyricsMatch reads the length and the difference", () {
    final match = LyricsMatch.tryParse(_track(1, duration: 212.4))!;
    expect(match.duration, const Duration(milliseconds: 212400));
    expect(
      match.differenceTo(const Duration(seconds: 210)),
      const Duration(milliseconds: 2400),
    );
    expect(match.differenceTo(null), isNull);
    expect(LyricsMatch.tryParse(_track(2, synced: false))!.isPlainOnly, isTrue);
  });
}
