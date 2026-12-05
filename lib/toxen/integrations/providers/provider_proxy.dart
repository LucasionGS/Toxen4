import "dart:convert";

import "package:http/http.dart" as http;

import "../../toxen_exception.dart";

/// The Toxen server's provider proxy (`PRV-05`), which the web build uses
/// because browsers can't call SoundCloud (CORS).
///
/// Routes are `<server>/providers/<provider>/<path>`. Calls carry the
/// session token as `Authorization: Bearer`; URLs a browser loads on its own
/// (audio, images) carry it as `?token=`.
final class ProviderProxy {
  /// Creates a proxy. The getters are read on every call, so a changed
  /// server or a new login takes effect at once.
  ProviderProxy({
    required this.readServer,
    required this.readToken,
    required this._client,
  });

  /// Reads the v1 base URL, such as `https://stream.toxen.net/api`.
  final String Function() readServer;

  /// Reads the session token, or `null` when logged out.
  final String? Function() readToken;

  final http.Client _client;

  /// The proxy URL of [path] (starting with `/`) for [provider]. Empty
  /// [params] values are left out.
  Uri uri(String provider, String path, [Map<String, Object?>? params]) {
    final query = {
      for (final entry in (params ?? const <String, Object?>{}).entries)
        if (entry.value != null && "${entry.value}".isNotEmpty)
          entry.key: "${entry.value}",
    };
    return Uri.parse("${readServer()}/providers/$provider$path")
        .replace(queryParameters: query.isEmpty ? null : query);
  }

  /// [url] with the session token added as `token`, for audio and images the
  /// browser loads without custom headers. Unchanged when logged out.
  Uri withToken(Uri url) {
    final token = readToken();
    if (token == null || token.isEmpty) return url;
    return url.replace(
      queryParameters: {...url.queryParameters, "token": token},
    );
  }

  /// GETs [url] as JSON. Throws a [ToxenException] with the server's error
  /// text, or `<fallback> (<status>).`, when the answer isn't 2xx.
  Future<Map<String, Object?>> getJson(Uri url, String fallback) async {
    final token = readToken();
    final http.Response response;
    try {
      response = await _client.get(
        url,
        headers: {
          "Accept": "application/json",
          if (token != null && token.isNotEmpty)
            "Authorization": "Bearer $token",
        },
      );
    } on http.ClientException catch (error) {
      throw ToxenException(
        "$fallback: the Toxen server can't be reached (${error.message}). "
        "Check your connection and the server address in Settings.",
      );
    }
    Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      body = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = body is Map ? body["error"] : null;
      throw ToxenException(
        error is String && error.isNotEmpty
            ? error
            : "$fallback (${response.statusCode}).",
      );
    }
    if (body is! Map<String, Object?>) {
      throw ToxenException(
        "$fallback: the Toxen server sent an answer Toxen doesn't expect.",
      );
    }
    return body;
  }
}
