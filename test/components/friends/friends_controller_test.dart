import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/friends/friend_row.dart";
import "package:toxen/components/friends/friends_controller.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/toxen/server/friends.dart";
import "package:toxen/toxen/server/friends_api.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";

import "../../fakes/fake_server_socket.dart";
import "../../fakes/fake_sync_server.dart";

const _url = "https://fake.example.test/api";

ServerClient _client(FakeSyncServer fake, String token) => ServerClient(
  transport: fake,
  readServer: () => _url,
  readToken: () => token,
  readDeviceId: () => "device-1",
  clientId: ServerConfig.clientId("0.0.0-test"),
);

/// Alice's controller, and Bob's API to act on the other side.
final class _Pair {
  _Pair() {
    aliceId = fake.addUser(email: "alice@example.test", name: "Alice");
    bobId = fake.addUser(email: "bob@example.test", name: "Bob");
    cyraId = fake.addUser(email: "cyra@example.test", name: "Cyra");
    final aliceToken = fake.tokenFor("alice@example.test");
    socket = FakeServerSocket(fake)
      ..connect(server: _url, token: aliceToken, deviceId: "device-1");
    bob = FriendsApi(_client(fake, fake.tokenFor("bob@example.test")));
    cyra = FriendsApi(_client(fake, fake.tokenFor("cyra@example.test")));
    controller = FriendsController(
      api: FriendsApi(_client(fake, aliceToken)),
      socket: socket,
      myId: aliceId,
    );
  }

  final fake = FakeSyncServer();
  late final int aliceId;
  late final int bobId;
  late final int cyraId;
  late final FakeServerSocket socket;
  late final FriendsApi bob;
  late final FriendsApi cyra;
  late final FriendsController controller;

  void close() {
    controller.dispose();
    socket.disconnect();
    fake.close();
    Notify.dismissAll();
  }
}

void main() {
  late _Pair pair;
  setUp(() => pair = _Pair());
  tearDown(() => pair.close());

  test("sends a request by e-mail and keeps it out of the list", () async {
    expect(await pair.controller.add("  bob@example.test "), isTrue);
    await pair.controller.refresh();
    expect(pair.controller.friends, isEmpty);
    expect((await pair.bob.list()).pending.single.requester.name, "Alice");
  });

  test("an unknown e-mail fails and reports false", () async {
    expect(await pair.controller.add("nobody@example.test"), isFalse);
    expect(await pair.controller.add("   "), isFalse);
    expect(pair.controller.isAdding, isFalse);
  });

  test("accepting a pending request makes a friend", () async {
    await pair.bob.sendRequest("alice@example.test");
    await pair.controller.refresh();
    final request = pair.controller.pending.single;
    expect(request.requester.name, "Bob");

    await pair.controller.accept(request);

    expect(pair.controller.pending, isEmpty);
    expect(pair.controller.friends.single.requester.name, "Bob");
    expect(
      pair.controller.friendOf(pair.controller.friends.single).id,
      pair.bobId,
    );
  });

  test("declining and removing drop the entries", () async {
    await pair.bob.sendRequest("alice@example.test");
    await pair.cyra.sendRequest("alice@example.test");
    await pair.controller.refresh();
    expect(pair.controller.pending, hasLength(2));
    final bobRequest = pair.controller.pending.firstWhere(
      (item) => item.requester.id == pair.bobId,
    );
    final cyraRequest = pair.controller.pending.firstWhere(
      (item) => item.requester.id == pair.cyraId,
    );

    await pair.controller.decline(bobRequest);
    await pair.controller.accept(cyraRequest);
    expect(pair.controller.pending, isEmpty);
    expect(pair.controller.friends, hasLength(1));

    await pair.controller.remove(pair.controller.friends.single);
    expect(pair.controller.friends, isEmpty);
    expect((await pair.cyra.list()).friends, isEmpty);
  });

  test("socket events add requests and friends and move presences", () async {
    await pair.controller.refresh();
    await pair.bob.sendRequest("alice@example.test");
    await Future<void>.delayed(Duration.zero);
    expect(pair.controller.pending.single.requester.name, "Bob");

    await pair.controller.accept(pair.controller.pending.single);
    await pair.controller.add("cyra@example.test");
    await pair.cyra.accept((await pair.cyra.list()).pending.single.id);
    await Future<void>.delayed(Duration.zero);
    expect(pair.controller.friends, hasLength(2));

    // Online friends come first, then the rest in their order
    pair.socket.emitPresence(
      FriendPresence(
        userId: pair.cyraId,
        online: true,
        nowPlaying: const NowPlaying(artist: "Quill", title: "Orchard"),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final first = pair.controller.friends.first;
    expect(pair.controller.friendOf(first).id, pair.cyraId);
    expect(
      activityText(pair.controller.presenceOf(pair.controller.friendOf(first))),
      "Quill — Orchard",
    );
    expect(pair.controller.isOnline(pair.controller.friends.last), isFalse);
  });

  test("activity text falls back to Online, Offline and a bare listen", () {
    expect(activityText(null), "Offline");
    expect(
      activityText(const FriendPresence(userId: 1, online: true)),
      "Online",
    );
    expect(
      activityText(
        const FriendPresence(userId: 1, online: true, nowPlaying: NowPlaying()),
      ),
      "Listening to music",
    );
    expect(avatarLetter("bob"), "B");
    expect(avatarLetter(""), "?");
  });
}
