import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storage/preview_fetch_queue.dart";
import "package:toxen/toxen/storage/song_storage.dart";

void main() {
  test(
    "runs at most the limit, then the newest waiting request first",
    () async {
      final queue = PreviewFetchQueue(limit: () => 3);
      final started = <int>[];
      final gates = <int, Completer<void>>{};
      final results = <Future<int>>[];
      for (var i = 0; i < 8; i++) {
        results.add(
          queue.run("bg$i.png", () async {
            started.add(i);
            await (gates[i] = Completer()).future;
            return i;
          }),
        );
      }
      expect(started, [0, 1, 2]);
      expect(queue.running, 3);
      expect(queue.waiting, 5);

      gates[1]!.complete();
      await pumpEventQueue();
      expect(started, [0, 1, 2, 7], reason: "last in, first out");
      gates[7]!.complete();
      gates[0]!.complete();
      await pumpEventQueue();
      expect(started, [0, 1, 2, 7, 6, 5]);
      for (final gate in [2, 6, 5]) {
        gates[gate]!.complete();
        await pumpEventQueue();
      }
      gates[4]!.complete();
      gates[3]!.complete();
      expect(await Future.wait(results), [0, 1, 2, 3, 4, 5, 6, 7]);
      expect(queue.running, 0);
    },
  );

  test("drops a waiting request that is no longer wanted", () async {
    final queue = PreviewFetchQueue(limit: () => 1);
    final gate = Completer<void>();
    var fetched = 0;
    final first = queue.run("a.png", () async {
      await gate.future;
      return "a";
    });
    var wanted = true;
    final second = queue.run("b.png", () async {
      fetched++;
      return "b";
    }, isWanted: () => wanted);
    wanted = false;
    gate.complete();
    expect(await first, "a");
    await expectLater(second, throwsA(isA<PreviewDroppedException>()));
    expect(fetched, 0);
  });

  test(
    "a failed request frees its slot and a raised limit is used on pump",
    () async {
      var limit = 1;
      final queue = PreviewFetchQueue(limit: () => limit);
      final gate = Completer<void>();
      final failing = queue.run<int>("a.png", () async {
        await gate.future;
        throw StateError("offline");
      });
      final waiting = [
        for (var i = 0; i < 2; i++)
          queue.run("b$i.png", () async {
            await Future<void>.delayed(Duration.zero);
            return i;
          }),
      ];
      expect(queue.waiting, 2);
      limit = 3;
      queue.pump();
      expect(queue.running, 3);
      gate.complete();
      await expectLater(failing, throwsStateError);
      expect(await Future.wait(waiting), [0, 1]);
      expect(queue.running, 0);
    },
  );
}
