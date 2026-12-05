import "dart:async";
import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/io_update_platform.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  group("IoUpdatePlatform.download", () {
    late HttpServer server;
    final body = utf8.encode("pretend installer ${"x" * 100000}");

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      unawaited(
        server.forEach((request) async {
          if (request.uri.path == "/ok") {
            request.response.add(body);
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
        }),
      );
    });

    tearDown(() => server.close(force: true));

    test("saves the file and hashes what it wrote", () async {
      final platform = IoUpdatePlatform();
      final progress = <int>[];
      final update = await platform.download(
        Uri.parse("http://127.0.0.1:${server.port}/ok"),
        "toxen4-test.bin",
        onProgress: (received, total) => progress.add(received),
      );
      addTearDown(() => platform.discard(update));

      expect(update.sha256, sha256.convert(body).toString());
      expect(File(update.path).readAsBytesSync(), body);
      expect(update.path, endsWith("toxen4-test.bin"));
      expect(progress.last, body.length);

      await platform.discard(update);
      expect(File(update.path).existsSync(), isFalse);
    });

    test("fails on a status other than 200", () async {
      await expectLater(
        IoUpdatePlatform().download(
          Uri.parse("http://127.0.0.1:${server.port}/missing"),
          "toxen4-test.bin",
        ),
        throwsA(isA<ToxenException>()),
      );
    });
  });
}
