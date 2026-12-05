// Serves the in-memory fake Toxen server (test/fakes/fake_sync_server.dart)
// over HTTP on 127.0.0.1, so a headless app run can log in, sync and use
// friends without the real server.
//
//   dart run tool/fake_server/fake_server.dart [--port 3999]
//
// Point the app at it with `remoteServer: "http://127.0.0.1:3999/api"` in a
// scratch settings file. The server has no socket: the app polls. It starts
// with two accounts (password "password"):
//
//   alice@example.test   bob@example.test
//
// Stop it with Ctrl+C or by killing the process you started. Nothing is
// stored on disk.
import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:toxen/toxen/server/server_transport.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../test/fakes/fake_sync_server.dart";

Future<void> main(List<String> args) async {
  var port = 3999;
  final portFlag = args.indexOf("--port");
  if (portFlag >= 0 && portFlag + 1 < args.length) {
    port = int.tryParse(args[portFlag + 1]) ?? port;
  }

  final fake = FakeSyncServer()
    ..addUser(email: "alice@example.test", name: "Alice")
    ..addUser(email: "bob@example.test", name: "Bob");

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln("Fake Toxen server on http://127.0.0.1:${server.port}/api");
  stdout.writeln("Accounts: alice@example.test, bob@example.test (password)");

  ProcessSignal.sigint.watch().listen((_) async {
    await server.close(force: true);
    exit(0);
  });

  await for (final request in server) {
    unawaited(_handle(fake, request));
  }
}

Future<void> _handle(FakeSyncServer fake, HttpRequest request) async {
  final response = request.response;
  try {
    final bytes = await _readAll(request);
    if (request.uri.path.startsWith(_adminPrefix)) {
      final (status, body) = await _admin(fake, request, bytes);
      response.statusCode = status;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(body));
      return;
    }
    final headers = <String, String>{};
    request.headers.forEach(
      (name, values) => headers[name] = values.join(", "),
    );
    final contentType = request.headers.contentType?.mimeType ?? "";
    final answer = await fake.send(
      ServerRequest(
        request.method,
        request.requestedUri,
        headers: headers,
        body: bytes.isEmpty && request.method != "PUT"
            ? null
            : ServerBytesBody(
                bytes,
                contentType: contentType.isEmpty
                    ? "application/octet-stream"
                    : contentType,
              ),
      ),
    );
    response.statusCode = answer.status;
    answer.headers.forEach((name, value) {
      if (name != "content-length") response.headers.set(name, value);
    });
    response.headers.set("access-control-allow-origin", "*");
    final body = await answer.readBytes();
    if (request.method != "HEAD") response.add(body);
  } on ServerException catch (error) {
    response.statusCode = HttpStatus.serviceUnavailable;
    response.write(error.message);
  } catch (error) {
    stderr.writeln("Fake server error: $error");
    response.statusCode = HttpStatus.internalServerError;
  } finally {
    await response.close();
  }
}

const _adminPrefix = "/admin/";

/// Test hooks for headless checks, outside `/api` so the app never calls
/// them:
///
///   GET  /admin/track?email=...&uid=...
///        the server's manifest of the track, or 404
///   POST /admin/commit-as {device, email, uid, info}
///        commits [info] to the track as another device (Toxen3 on another
///        machine), on top of its current rev; answers the commit's reply
Future<(int, Object?)> _admin(
  FakeSyncServer fake,
  HttpRequest request,
  Uint8List bytes,
) async {
  final route = request.uri.path.substring(_adminPrefix.length);
  final query = request.uri.queryParameters;
  try {
    switch ((request.method, route)) {
      case ("GET", "track"):
        final track = fake.trackOf(query["email"] ?? "", query["uid"] ?? "");
        if (track == null) return (404, {"error": "No such track."});
        return (200, track);
      case ("POST", "commit-as"):
        final body = jsonDecode(utf8.decode(bytes));
        if (body is! Map<String, Object?>) {
          return (400, {"error": "Send a JSON object."});
        }
        final email = body["email"];
        final uid = body["uid"];
        final info = body["info"];
        if (email is! String || uid is! String || info is! Map) {
          return (400, {"error": "email, uid and info are required."});
        }
        final current = fake.trackOf(email, uid);
        final reply = await fake.commitAs(
          "${body["device"] ?? "fake-server-admin"}",
          email: email,
          uid: uid,
          baseRev: current?["rev"] as int?,
          info: info.cast<String, Object?>(),
        );
        return (reply.status, reply.json);
    }
    return (404, {"error": "Unknown admin route."});
  } on StateError catch (error) {
    return (400, {"error": error.message});
  } on FormatException catch (error) {
    return (400, {"error": error.message});
  }
}

Future<Uint8List> _readAll(HttpRequest request) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in request) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}
