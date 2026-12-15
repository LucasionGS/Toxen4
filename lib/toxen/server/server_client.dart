import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";

import "../toxen_exception.dart";
import "server_config.dart";
import "server_transport.dart";

/// The one way Toxen talks HTTP to its server (v1, v2 and v3).
///
/// Builds URLs from the current server, adds `Authorization: Bearer`,
/// [ServerConfig.deviceHeader] and [ServerConfig.clientHeader], encodes JSON
/// and turns unexpected answers into a `ServerException`. Never sends
/// cookies, so the server's CORS answer needs no
/// `Access-Control-Allow-Credentials`.
///
/// Created once in `bootstrap.dart` with the real transport, and in tests
/// with `FakeSyncServer`.
final class ServerClient {
  /// Creates a client. The getters are read on every request.
  ServerClient({
    required this.transport,
    required this.readServer,
    required this.readToken,
    required this.readDeviceId,
    required this.clientId,
    this.idleTimeout = defaultIdleTimeout,
  });

  /// The default [idleTimeout].
  static const defaultIdleTimeout = Duration(seconds: 60);

  /// How long a request may go without progress (a body chunk sent, the
  /// answer's headers, a chunk of its body) before it fails with a
  /// `ServerException`, so a stalled connection never hangs a caller.
  final Duration idleTimeout;

  /// Sends the requests.
  final ServerTransport transport;

  /// The [ServerConfig.clientHeader] value, `toxen4/<version>`.
  final String clientId;

  /// Reads the v1 base URL (`ServerConfig.resolve` of the setting).
  final String Function() readServer;

  /// Reads the session token (`Account.token`).
  final String? Function() readToken;

  /// Reads this device's id (`SyncState.machine.deviceId`).
  final String? Function() readDeviceId;

  /// The v1 base URL, such as `https://stream.toxen.net/api`.
  String get server => readServer();

  /// The current session token, or `null` when logged out.
  String? get token => readToken();

  /// This device's id, or `null` before `SyncState.loadMachine`.
  String? get deviceId => readDeviceId();

  /// `<server><path>` for a v1 route such as `/login`. [path] starts with
  /// `/` and is already encoded (see [encodePath]).
  Uri v1(String path, {Map<String, String>? query}) {
    final uri = Uri.parse("$server$path");
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: {...uri.queryParameters, ...query});
  }

  /// `<server>/v2<path>` for a sync route such as `/sync/changes`.
  Uri v2(String path, {Map<String, String>? query}) {
    return v1("/v2$path", query: query);
  }

  /// `<server>/v3<path>` for a Toxen4-only route such as `/admin/stats`.
  Uri v3(String path, {Map<String, String>? query}) {
    return v1("/v3$path", query: query);
  }

  /// The request headers: bearer token, device id and client id when known.
  Map<String, String> headers() {
    final token = this.token;
    final deviceId = this.deviceId;
    return {
      if (token != null && token.isNotEmpty) "Authorization": "Bearer $token",
      if (deviceId != null && deviceId.isNotEmpty)
        ServerConfig.deviceHeader: deviceId,
      if (!kIsWeb || ServerConfig.clientHeaderOnWeb)
        ServerConfig.clientHeader: clientId,
    };
  }

  /// Sends a request with the standard headers. [json] is encoded as the
  /// body when given; otherwise [body] is sent as is. [extraHeaders] are
  /// added to the standard ones (the admin session).
  ///
  /// Returns any status; only a missing response throws a
  /// `ServerException` (status `0`): no connection, [abort] completed, or
  /// no progress for [idleTimeout]. The idle watch goes on while the
  /// answer's body is read.
  Future<ServerResponse> send(
    String method,
    Uri uri, {
    Object? json,
    ServerRequestBody? body,
    Map<String, String>? extraHeaders,
    Future<void>? abort,
  }) async {
    final requestBody = json != null
        ? ServerBytesBody(
            Uint8List.fromList(utf8.encode(jsonEncode(json))),
            contentType: "application/json",
          )
        : body;

    // Completes (and aborts the request) on the first of: the caller's
    // abort, no progress for idleTimeout
    final stopped = Completer<ServerException>();
    void stop(ServerException error) {
      if (!stopped.isCompleted) stopped.complete(error);
    }

    Timer? idle;
    void touch() {
      idle?.cancel();
      idle = Timer(idleTimeout, () => stop(_stalled(method, uri)));
    }

    if (abort != null) {
      unawaited(
        abort.then(
          (_) => stop(const ServerException("The request was cancelled.")),
          onError: (Object _) {},
        ),
      );
    }
    final watched = switch (requestBody) {
      ServerStreamBody() => ServerStreamBody(
        () => requestBody.open().map((chunk) {
          touch();
          return chunk;
        }),
        length: requestBody.length,
        contentType: requestBody.contentType,
      ),
      _ => requestBody,
    };

    touch();
    final sending = transport.send(
      ServerRequest(
        method,
        uri,
        headers: {"Accept": "application/json", ...headers(), ...?extraHeaders},
        body: watched,
        abort: stopped.future,
      ),
    );
    final ServerResponse response;
    try {
      response = await Future.any([
        sending,
        stopped.future.then<ServerResponse>((error) => throw error),
      ]);
    } catch (_) {
      idle?.cancel();
      // The transport fails too once aborted; the first error is thrown
      unawaited(sending.then((_) {}, onError: (Object _) {}));
      rethrow;
    }
    idle?.cancel();
    if (stopped.isCompleted) throw await stopped.future;
    return ServerResponse(
      status: response.status,
      headers: response.headers,
      body: response.body.timeout(
        idleTimeout,
        onTimeout: (sink) {
          final error = _stalled(method, uri);
          stop(error);
          sink
            ..addError(error)
            ..close();
        },
      ),
      reasonPhrase: response.reasonPhrase,
    );
  }

  ServerException _stalled(String method, Uri uri) => ServerException(
    "The Toxen server stopped answering ($method ${uri.path}). Check the "
    "connection and try again.",
  );

  /// Sends a request and decodes the JSON answer.
  ///
  /// A 2xx answers [ServerJson] with the decoded body. A status in
  /// [expected] with a JSON error body also answers, so the caller can
  /// branch on it. Anything else throws a `ServerException` carrying the
  /// server's `error` text, `code` and `Retry-After`. A 2xx that isn't JSON
  /// (an old server, a proxy page) throws too, except for `HEAD`.
  Future<ServerJson> sendJson(
    String method,
    Uri uri, {
    Object? json,
    ServerRequestBody? body,
    Set<int> expected = const {},
    Map<String, String>? extraHeaders,
    Future<void>? abort,
  }) async {
    final response = await send(
      method,
      uri,
      json: json,
      body: body,
      extraHeaders: extraHeaders,
      abort: abort,
    );
    final text = method == "HEAD" ? "" : await _readText(response);
    Object? decoded;
    var isJson = false;
    if (text.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(text);
        isJson = true;
      } on FormatException {
        // Not JSON: an old server, a proxy error page, or the web client
        // served for an unknown route.
      }
    }
    if (response.isOk) {
      if (method != "HEAD" && text.trim().isNotEmpty && !isJson) {
        throw ServerException(
          "The Toxen server sent an answer that isn't JSON ($method ${uri.path}). "
          "Check the server address in Settings.",
          status: response.status,
        );
      }
      return ServerJson(response.status, decoded, headers: response.headers);
    }
    if (expected.contains(response.status) && decoded is Map) {
      return ServerJson(response.status, decoded, headers: response.headers);
    }
    throw exceptionFor(response, method, uri, decoded: decoded);
  }

  /// The `ServerException` for a non-2xx [response]: the server's `error`
  /// text when it sent one, its `code` and `Retry-After`. Pass [decoded]
  /// when the body was read already, otherwise it is read here.
  static ServerException exceptionFor(
    ServerResponse response,
    String method,
    Uri uri, {
    Object? decoded,
  }) {
    final body = decoded is Map ? decoded : null;
    final error = body?["error"];
    final code = body?["code"];
    final reason = response.reasonPhrase.isEmpty
        ? ""
        : " ${response.reasonPhrase}";
    return ServerException(
      error is String && error.isNotEmpty
          ? error
          : "$method ${uri.path} failed with ${response.status}$reason.",
      status: response.status,
      code: code is String ? code : null,
      retryAfter: _retryAfter(
        response.headers["retry-after"] ?? response.headers["ratelimit-reset"],
      ),
    );
  }

  /// Reads a non-2xx [response] to its end and returns its exception. For
  /// streamed answers that are not JSON-decoded by [sendJson].
  static Future<ServerException> exceptionForResponse(
    ServerResponse response,
    String method,
    Uri uri,
  ) async {
    Object? decoded;
    try {
      decoded = jsonDecode(await _readText(response));
    } on FormatException {
      decoded = null;
    }
    return exceptionFor(response, method, uri, decoded: decoded);
  }

  static Future<String> _readText(ServerResponse response) async {
    try {
      return await response.readText();
    } on ServerException {
      rethrow;
    } catch (error) {
      throw ServerException(
        "The connection to the Toxen server broke while reading the answer.",
        cause: error,
      );
    }
  }

  static Duration? _retryAfter(String? value) {
    if (value == null) return null;
    final seconds = num.tryParse(value.trim());
    if (seconds != null) {
      return Duration(milliseconds: (seconds * 1000).round().clamp(0, 1 << 40));
    }
    final date =
        _parseHttpDate(value.trim()) ?? DateTime.tryParse(value.trim());
    if (date == null) return null;
    final wait = date.difference(DateTime.now());
    return wait.isNegative ? Duration.zero : wait;
  }

  // Example: `Wed, 21 Oct 2015 07:28:00 GMT`
  static final _httpDate = RegExp(
    r"^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+"
    r"(\d{2}):(\d{2}):(\d{2})\s+(?:GMT|UTC|Z)$",
  );

  static const _months = [
    "jan", "feb", "mar", "apr", "may", "jun", //
    "jul", "aug", "sep", "oct", "nov", "dec",
  ];

  /// Reads an RFC 1123 date (the HTTP-date form of `Retry-After`) without
  /// dart:io, which the web build can't use. Returns `null` for anything else.
  static DateTime? _parseHttpDate(String value) {
    final match = _httpDate.firstMatch(value);
    if (match == null) return null;
    final month = _months.indexOf(match.group(2)!.toLowerCase());
    if (month < 0) return null;
    int part(int group) => int.parse(match.group(group)!);
    return DateTime.utc(part(3), month + 1, part(1), part(4), part(5), part(6));
  }

  /// Encodes each `/`-separated segment of a relative file path, keeping
  /// the separators (`:path(*)` routes).
  static String encodePath(String relPath) {
    return relPath.split("/").map(Uri.encodeComponent).join("/");
  }
}

/// A decoded JSON answer from [ServerClient.sendJson].
final class ServerJson {
  /// Creates an answer.
  const ServerJson(this.status, this.body, {this.headers = const {}});

  /// HTTP status.
  final int status;

  /// The decoded body, or `null` for an empty body.
  final Object? body;

  /// Response headers, names in lower case.
  final Map<String, String> headers;

  /// Whether [status] is 2xx.
  bool get isOk => status >= 200 && status < 300;

  /// [body] as a JSON object. Throws a `ServerException` when it isn't one.
  Map<String, Object?> get object {
    final body = this.body;
    if (body is Map<String, Object?>) return body;
    throw ServerException(
      "The Toxen server sent an answer that isn't what Toxen expects. "
      "The server may be newer or older than this app.",
      status: status,
    );
  }
}
