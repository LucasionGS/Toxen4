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

Future<Uint8List> _readAll(HttpRequest request) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in request) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}
