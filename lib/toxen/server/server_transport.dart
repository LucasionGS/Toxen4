import "dart:convert";
import "dart:typed_data";

/// Sends one HTTP request to the Toxen server and hands back the streamed
/// answer.
///
/// The seam between the server code and the network. The app uses
/// `HttpServerTransport` (`package:http`, which picks `dart:io` or the
/// browser's `fetch` by itself); tests and `tool/fake_server/` use
/// `FakeSyncServer`, which answers in memory. Everything above this
/// ([ServerClient], `HttpSyncApi`, `Account`, `FriendsApi`) is the same code
/// in both.
abstract interface class ServerTransport {
  /// Sends [request]. Completes once the status and headers arrived; the
  /// body streams afterwards.
  ///
  /// Throws a `ServerException` with status `0` when no response arrives
  /// (offline, DNS, TLS, CORS) or when [ServerRequest.abort] completes first.
  Future<ServerResponse> send(ServerRequest request);

  /// Frees the connection pool. Requests after this throw.
  void close();
}

/// One request for [ServerTransport.send].
final class ServerRequest {
  /// Creates a request.
  const ServerRequest(
    this.method,
    this.uri, {
    this.headers = const {},
    this.body,
    this.abort,
  });

  /// `GET`, `HEAD`, `POST`, `PUT` or `DELETE`.
  final String method;

  /// The full URL, query included.
  final Uri uri;

  /// Request headers. `Content-Type` and `Content-Length` come from [body].
  final Map<String, String> headers;

  /// The body, or `null` for none.
  final ServerRequestBody? body;

  /// Cancels the request when it completes (a stopped transfer).
  final Future<void>? abort;
}

/// What a [ServerRequest] sends.
sealed class ServerRequestBody {
  const ServerRequestBody();

  /// The `Content-Type` header.
  String get contentType;

  /// The `Content-Length` header. Always known: the server refuses blob
  /// uploads without it (`length_required`).
  int get length;
}

/// A body held in memory: JSON, or a small file.
final class ServerBytesBody extends ServerRequestBody {
  /// Wraps [bytes].
  const ServerBytesBody(
    this.bytes, {
    this.contentType = "application/octet-stream",
  });

  /// The bytes to send.
  final Uint8List bytes;

  @override
  final String contentType;

  @override
  int get length => bytes.length;
}

/// A body streamed from storage without reading it into memory (`SYNC-19`).
final class ServerStreamBody extends ServerRequestBody {
  /// Wraps a stream of exactly [length] bytes.
  const ServerStreamBody(
    this.open, {
    required this.length,
    this.contentType = "application/octet-stream",
  });

  /// Opens a fresh stream of the content. Called again for a retry.
  final Stream<List<int>> Function() open;

  @override
  final int length;

  @override
  final String contentType;
}

/// The answer to a [ServerRequest].
final class ServerResponse {
  /// Creates a response.
  const ServerResponse({
    required this.status,
    required this.headers,
    required this.body,
    this.reasonPhrase = "",
  });

  /// HTTP status.
  final int status;

  /// Response headers, names in lower case.
  final Map<String, String> headers;

  /// The body. Single subscription: read it once, or drain it.
  final Stream<List<int>> body;

  /// The status text, such as `Not Found`. May be empty.
  final String reasonPhrase;

  /// Whether [status] is 2xx.
  bool get isOk => status >= 200 && status < 300;

  /// `Content-Length`, or `null` when the server didn't send one.
  int? get contentLength => int.tryParse(headers["content-length"] ?? "");

  /// Reads the whole body.
  Future<Uint8List> readBytes() async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in body) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  /// Reads the whole body as UTF-8 text.
  Future<String> readText() async {
    return utf8.decode(await readBytes(), allowMalformed: true);
  }
}
