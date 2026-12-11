import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";
import "package:http/http.dart" as http;

import "../../toxen_exception.dart";
import "lyrics_match.dart";

/// Looks up lyrics on LRCLIB (https://lrclib.net), a free public lyrics
/// database that needs no API key and answers with CORS headers, so it
/// works from the web build too.
///
/// Pure over the injected [http.Client]; the caller owns and closes it.
class LrclibClient {
  /// Creates a client. [userAgent] is sent on every request (`Toxen4/<version>`).
  LrclibClient(
    this._client, {
    required this.userAgent,
    this.timeout = const Duration(seconds: 10),
    this.baseUrl = "https://lrclib.net",
  });

  final http.Client _client;

  /// The `User-Agent` header LRCLIB asks clients to send.
  final String userAgent;

  /// How long one request may take before it counts as failed.
  final Duration timeout;

  /// The service's address, without a trailing slash.
  final String baseUrl;

  /// Finds lyrics for a song, best match first.
  ///
  /// Asks for an exact match first (`/api/get`, which needs [title] and
  /// [artist]), then searches (`/api/search`) and merges both. [album] and
  /// [duration] sharpen the exact lookup and the ranking. Matches rank
  /// synced before plain before none, then by the smallest difference to
  /// [duration], then exact title and artist first.
  ///
  /// Throws a [LyricsLookupException] when LRCLIB can't be reached or
  /// answers with an error or nonsense. An empty list means nothing was
  /// found.
  Future<List<LyricsMatch>> find({
    required String title,
    String? artist,
    String? album,
    Duration? duration,
  }) async {
    final wantedTitle = title.trim();
    final wantedArtist = artist?.trim() ?? "";
    final wantedAlbum = album?.trim() ?? "";
    final found = <int, LyricsMatch>{};

    if (wantedTitle.isNotEmpty && wantedArtist.isNotEmpty) {
      final exact = await _get({
        "track_name": wantedTitle,
        "artist_name": wantedArtist,
        if (wantedAlbum.isNotEmpty) "album_name": wantedAlbum,
        if (duration != null && duration > Duration.zero)
          "duration": "${(duration.inMilliseconds / 1000).round()}",
      });
      if (exact != null) {
        final match = LyricsMatch.tryParse(exact);
        if (match != null) found[match.id] = match;
      }
    }

    final results = await _search({
      if (wantedTitle.isNotEmpty) "track_name": wantedTitle,
      if (wantedArtist.isNotEmpty) "artist_name": wantedArtist,
      if (wantedAlbum.isNotEmpty) "album_name": wantedAlbum,
    });
    for (final match in results) {
      found.putIfAbsent(match.id, () => match);
    }
    return rank(
      found.values,
      title: wantedTitle,
      artist: wantedArtist,
      duration: duration,
    );
  }

  /// Free-text search (`q=`), for a search box. Ranked like [find] without
  /// the title and artist rule.
  ///
  /// Throws a [LyricsLookupException] like [find].
  Future<List<LyricsMatch>> search(String query, {Duration? duration}) async {
    final text = query.trim();
    if (text.isEmpty) return const [];
    return rank(await _search({"q": text}), duration: duration);
  }

  /// Sorts [matches] best first (see [find]) without changing the order of
  /// equal ones.
  static List<LyricsMatch> rank(
    Iterable<LyricsMatch> matches, {
    String title = "",
    String artist = "",
    Duration? duration,
  }) {
    final wantedTitle = _normalize(title);
    final wantedArtist = _normalize(artist);
    final entries = [
      for (final (index, match) in matches.indexed)
        (
          index: index,
          match: match,
          tier: match.hasSynced ? 0 : (match.plainLyrics != null ? 1 : 2),
          difference:
              match.differenceTo(duration)?.inMilliseconds ?? _unknownLength,
          exact:
              wantedTitle.isNotEmpty &&
              _normalize(match.trackName) == wantedTitle &&
              (wantedArtist.isEmpty ||
                  _normalize(match.artistName).contains(wantedArtist)),
        ),
    ];
    entries.sort((a, b) {
      var order = a.tier.compareTo(b.tier);
      if (order != 0) return order;
      order = a.difference.compareTo(b.difference);
      if (order != 0) return order;
      if (a.exact != b.exact) return a.exact ? -1 : 1;
      return a.index.compareTo(b.index);
    });
    return [for (final entry in entries) entry.match];
  }

  static const _unknownLength = 1 << 40;

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r"\s+"), " ").trim();

  Future<Map<String, Object?>?> _get(Map<String, String> query) async {
    final body = await _request("/api/get", query, allowNotFound: true);
    if (body == null) return null;
    if (body is! Map<String, Object?>) throw _unreadable();
    return body;
  }

  Future<List<LyricsMatch>> _search(Map<String, String> query) async {
    if (query.isEmpty) return const [];
    final body = await _request("/api/search", query);
    if (body is! List) throw _unreadable();
    return [for (final entry in body) ?LyricsMatch.tryParse(entry)];
  }

  Future<Object?> _request(
    String path,
    Map<String, String> query, {
    bool allowNotFound = false,
  }) async {
    final uri = Uri.parse("$baseUrl$path").replace(queryParameters: query);
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {if (!kIsWeb) "User-Agent": userAgent})
          .timeout(timeout);
    } on TimeoutException catch (error) {
      throw LyricsLookupException(
        "LRCLIB didn't answer in time. Check your internet connection and "
        "try again.",
        cause: error,
      );
    } on Exception catch (error) {
      // TLS and proxy failures arrive as other types than ClientException
      throw LyricsLookupException(
        "Couldn't reach LRCLIB. Check your internet connection and try "
        "again.",
        cause: error,
      );
    }
    if (response.statusCode == 404 && allowNotFound) return null;
    if (response.statusCode != 200) {
      throw LyricsLookupException(
        "LRCLIB answered with an error (${response.statusCode}). Try again "
        "in a few minutes.",
      );
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException catch (error) {
      throw _unreadable(error);
    }
  }

  LyricsLookupException _unreadable([Object? cause]) => LyricsLookupException(
    "LRCLIB sent an answer Toxen can't read. Try again in a few minutes.",
    cause: cause,
  );
}
