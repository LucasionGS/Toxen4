import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/shell/file_drop_host.dart";

void main() {
  group("DropQueue", () {
    test("jobs run one after another in order", () async {
      final log = <String>[];
      final queue = DropQueue((error) => log.add("error $error"));
      final first = queue.add(() async {
        log.add("first start");
        await Future<void>.delayed(const Duration(milliseconds: 20));
        log.add("first end");
      });
      final second = queue.add(() async => log.add("second"));
      await Future.wait([first, second]);
      expect(log, ["first start", "first end", "second"]);
    });

    test("a job that throws is reported and later jobs still run", () async {
      final errors = <Object>[];
      var ran = false;
      final queue = DropQueue(errors.add);
      unawaited(queue.add(() async => throw StateError("boom")));
      await queue.add(() async => ran = true);
      expect(errors, hasLength(1));
      expect(errors.single, isA<StateError>());
      expect(ran, isTrue);
    });
  });
}
