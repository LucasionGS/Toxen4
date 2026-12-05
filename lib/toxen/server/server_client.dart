import "server_config.dart";
import "server_transport.dart";

/// The one way Toxen talks HTTP to its server (v1 and v2).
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
  });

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
    // TODO(builder): Uri.parse("$server$path") with query parameters.
    throw UnimplementedError();
  }

  /// `<server>/v2<path>` for a sync route such as `/sync/changes`.
  Uri v2(String path, {Map<String, String>? query}) {
    // TODO(builder): v1("/v2$path", query: query).
    throw UnimplementedError();
  }

  /// The request headers: bearer token, device id and client id when known.
  Map<String, String> headers() {
    // TODO(builder): build the header map.
    throw UnimplementedError();
  }

  /// Sends a request with the standard headers. [json] is encoded as the
  /// body when given; otherwise [body] is sent as is.
  ///
  /// Returns any status; only a missing response throws a
  /// `ServerException` (status `0`).
  Future<ServerResponse> send(
    String method,
    Uri uri, {
    Object? json,
    ServerRequestBody? body,
    Future<void>? abort,
  }) {
    // TODO(builder): encode json, add headers, call transport.send.
    throw UnimplementedError();
  }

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
  }) {
    // TODO(builder): send, read text, jsonDecode, map errors.
    throw UnimplementedError();
  }

  /// Encodes each `/`-separated segment of a relative file path, keeping
  /// the separators (`:path(*)` routes).
  static String encodePath(String relPath) {
    // TODO(builder): split("/").map(Uri.encodeComponent).join("/").
    throw UnimplementedError();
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
    // TODO(builder): cast or throw ServerException("…isn't what Toxen expects…").
    throw UnimplementedError();
  }
}
