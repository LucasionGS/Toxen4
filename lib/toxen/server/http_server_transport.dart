import "dart:async";
import "dart:typed_data";

import "package:http/http.dart" as http;

import "../toxen_exception.dart";
import "http_client_factory.dart";
import "server_transport.dart";

/// [ServerTransport] over `package:http`, which uses `dart:io` natively and
/// the browser's `fetch`/XHR on the web.
///
/// Streamed bodies are piped without reading them into memory on native
/// builds (`SYNC-19`); the browser client buffers them.
final class HttpServerTransport implements ServerTransport {
  /// Creates a transport. Pass [client] to share or fake the connection
  /// pool; the default one gives up on a connection that isn't made within
  /// [connectionTimeout] (native builds).
  HttpServerTransport({
    http.Client? client,
    Duration connectionTimeout = defaultConnectionTimeout,
  }) : _client =
           client ?? createHttpClient(connectionTimeout: connectionTimeout);

  /// How long the default client waits for a connection.
  static const defaultConnectionTimeout = Duration(seconds: 15);

  final http.Client _client;

  @override
  Future<ServerResponse> send(ServerRequest request) async {
    final body = request.body;
    final http.BaseRequest outgoing;
    Future<void>? piping;
    switch (body) {
      case ServerStreamBody():
        final streamed = http.AbortableStreamedRequest(
          request.method,
          request.uri,
          abortTrigger: request.abort,
        );
        streamed.contentLength = body.length;
        piping = _pipe(body, streamed);
        outgoing = streamed;
      case ServerBytesBody():
        final bytes = http.AbortableRequest(
          request.method,
          request.uri,
          abortTrigger: request.abort,
        );
        bytes.bodyBytes = body.bytes;
        outgoing = bytes;
      case null:
        outgoing = http.AbortableRequest(
          request.method,
          request.uri,
          abortTrigger: request.abort,
        );
    }
    outgoing.headers.addAll(request.headers);
    if (body != null) outgoing.headers["Content-Type"] = body.contentType;

    final http.StreamedResponse response;
    try {
      response = await _client.send(outgoing);
    } on http.RequestAbortedException catch (error) {
      throw ServerException("The request was cancelled.", cause: error);
    } on http.ClientException catch (error) {
      throw ServerException(
        "Can't reach the Toxen server: ${error.message}",
        cause: error,
      );
    } on ServerException {
      rethrow;
    } catch (error) {
      throw ServerException(
        "Can't reach the Toxen server: $error",
        cause: error,
      );
    } finally {
      if (piping != null) unawaited(piping.catchError((Object _) {}));
    }
    return ServerResponse(
      status: response.statusCode,
      headers: {
        for (final entry in response.headers.entries)
          entry.key.toLowerCase(): entry.value,
      },
      body: response.stream.handleError((Object error) {
        throw ServerException(
          "The connection to the Toxen server broke.",
          cause: error,
        );
      }),
      reasonPhrase: response.reasonPhrase ?? "",
    );
  }

  Future<void> _pipe(
    ServerStreamBody body,
    http.AbortableStreamedRequest request,
  ) async {
    try {
      await request.sink.addStream(
        body.open().map(
          (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
        ),
      );
    } catch (error) {
      request.sink.addError(error);
    } finally {
      await request.sink.close();
    }
  }

  @override
  void close() => _client.close();
}
