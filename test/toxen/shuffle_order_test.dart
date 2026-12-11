import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/shuffle_order.dart";

List<String> _uids(int count) => [for (var i = 0; i < count; i++) "s$i"];

List<String> _take(ShuffleOrder order, List<String> uids, int count) => [
  for (var i = 0; i < count; i++) order.next(uids)!,
];

void main() {
  test("plays every song once per cycle", () {
    final uids = _uids(12);
    final order = ShuffleOrder(Random(1));
    for (var cycle = 0; cycle < 5; cycle++) {
      expect(_take(order, uids, uids.length).toSet(), uids.toSet());
    }
  });

  test("a new cycle never starts with the song that just played", () {
    final uids = _uids(3);
    for (var seed = 0; seed < 200; seed++) {
      final order = ShuffleOrder(Random(seed));
      final plays = _take(order, uids, 30);
      for (var i = 1; i < plays.length; i++) {
        expect(plays[i], isNot(plays[i - 1]), reason: "seed $seed, play $i");
      }
    }
  });

  test("a single song repeats", () {
    final order = ShuffleOrder(Random(1));
    expect(_take(order, ["only"], 3), ["only", "only", "only"]);
  });

  test("an empty list has no next song", () {
    final order = ShuffleOrder(Random(1));
    expect(order.next(const []), isNull);
    expect(order.upcoming(const []), isEmpty);
  });

  test("upcoming shows the order next will follow", () {
    final uids = _uids(6);
    final order = ShuffleOrder(Random(4));
    order.next(uids);
    final preview = order.upcoming(uids);
    expect(preview, hasLength(5));
    expect(order.upcoming(uids), preview);
    expect(_take(order, uids, 5), preview);
  });

  test("upcoming is limited and shows the next cycle when this one is used "
      "up", () {
    final uids = _uids(5);
    final order = ShuffleOrder(Random(2));
    final first = _take(order, uids, 5);
    final preview = order.upcoming(uids, limit: 3);
    expect(preview, hasLength(3));
    expect(preview.first, isNot(first.last));
    expect(order.next(uids), preview.first);
  });

  test("a song that left the list is dropped", () {
    final uids = _uids(6);
    final order = ShuffleOrder(Random(3));
    order.next(uids);
    final shrunk = uids.where((uid) => uid != "s2" && uid != "s4").toList();
    final rest = order.upcoming(shrunk);
    expect(rest, isNot(contains("s2")));
    expect(rest, isNot(contains("s4")));
    final cycle = [..._take(order, shrunk, rest.length)];
    expect(cycle, rest);
  });

  test("a new song is played in the current cycle", () {
    final uids = _uids(5);
    final order = ShuffleOrder(Random(5));
    final played = _take(order, uids, 2);
    final grown = [...uids, "new"];
    final rest = _take(order, grown, 4);
    expect(rest, contains("new"));
    expect({...played, ...rest}, grown.toSet());
  });

  test("a changed list plays every song of it once", () {
    final order = ShuffleOrder(Random(6));
    _take(order, _uids(4), 2);
    final other = ["x", "y", "z"];
    expect(_take(order, other, 3).toSet(), other.toSet());
  });

  test("a song picked by hand counts as played", () {
    final uids = _uids(6);
    final order = ShuffleOrder(Random(7));
    order.markPlayed("s3");
    final cycle = _take(order, uids, 5);
    expect(cycle, isNot(contains("s3")));
    expect(cycle.toSet(), uids.toSet()..remove("s3"));
  });

  test("a hand-picked song in the middle of a cycle isn't played again", () {
    final uids = _uids(6);
    final order = ShuffleOrder(Random(8));
    _take(order, uids, 2);
    final upcoming = order.upcoming(uids);
    order.markPlayed(upcoming[1]);
    final rest = _take(order, uids, 3);
    expect(rest, isNot(contains(upcoming[1])));
    expect(rest.toSet(), {...upcoming}..remove(upcoming[1]));
  });

  test("reset starts a fresh cycle", () {
    final uids = _uids(4);
    final order = ShuffleOrder(Random(9));
    _take(order, uids, 3);
    order.reset();
    expect(_take(order, uids, 4).toSet(), uids.toSet());
  });
}
