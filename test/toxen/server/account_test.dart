import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:flutter_secure_storage/flutter_secure_storage.dart";
import "package:flutter_test/flutter_test.dart";
import "package:http/http.dart" as http;
import "package:http/testing.dart" as http_testing;
import "package:toxen/toxen/platform/secret_store.dart";
import "package:toxen/toxen/platform/secure_secret_store.dart";
import "package:toxen/toxen/result.dart";
import "package:toxen/toxen/server/account.dart";
import "package:toxen/toxen/server/billing.dart";
import "package:toxen/toxen/server/friends_api.dart";
import "package:toxen/toxen/server/http_server_transport.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/server/server_transport.dart";
import "package:toxen/toxen/server/storage_tier.dart";
import "package:toxen/toxen/server/user.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../fakes/fake_sync_server.dart";

const _server = "https://fake.example.test/api";

ServerClient _client(
  ServerTransport transport, {
  String? Function()? token,
  String? deviceId = "device-1",
  String Function()? server,
}) {
  return ServerClient(
    transport: transport,
    readServer: server ?? () => _server,
    readToken: token ?? () => Account.token,
    readDeviceId: () => deviceId,
    clientId: ServerConfig.clientId("0.0.0-test"),
  );
}

/// Answers every request with the same text, like a proxy error page.
final class _StaticTransport implements ServerTransport {
  _StaticTransport(this.status, this.text);

  final int status;
  final String text;

  @override
  Future<ServerResponse> send(ServerRequest request) async {
    return ServerResponse(
      status: status,
      headers: const {},
      body: Stream.value(Uint8List.fromList(utf8.encode(text))),
    );
  }

  @override
  void close() {}
}

void main() {
  group("ServerConfig.resolve", () {
    test("falls back to the default and dev servers", () {
      expect(ServerConfig.resolve(null), ServerConfig.defaultServer);
      expect(ServerConfig.resolve("   "), ServerConfig.defaultServer);
      expect(ServerConfig.resolve("", dev: true), ServerConfig.devServer);
    });

    test("rewrites tx:// and txs:// and strips trailing slashes", () {
      expect(
        ServerConfig.resolve("tx://localhost:3000/api"),
        "http://localhost:3000/api",
      );
      expect(
        ServerConfig.resolve("txs://example.test/api//"),
        "https://example.test/api",
      );
      expect(
        ServerConfig.resolve("https://example.test/api"),
        "https://example.test/api",
      );
    });
  });

  group("ServerClient", () {
    late FakeSyncServer fake;

    setUp(() {
      fake = FakeSyncServer();
      Account.reset();
    });

    test("builds URLs and encodes paths", () {
      final client = _client(fake);
      expect(client.v1("/login").toString(), "$_server/login");
      expect(
        client.v2("/sync/changes", query: {"since": "3"}).toString(),
        "$_server/v2/sync/changes?since=3",
      );
      expect(
        ServerClient.encodePath("a b/c#d/é.mp3"),
        "a%20b/c%23d/%C3%A9.mp3",
      );
    });

    test("sends the bearer token, device and client headers", () {
      final signedIn = _client(fake, token: () => "abc").headers();
      expect(signedIn["Authorization"], "Bearer abc");
      expect(signedIn[ServerConfig.deviceHeader], "device-1");
      expect(signedIn[ServerConfig.clientHeader], "toxen4/0.0.0-test");
      final anonymous = _client(fake, token: () => null, deviceId: null);
      expect(anonymous.headers().keys, ["X-Toxen-Client"]);
    });

    test("turns an error answer into a ServerException", () async {
      final client = _client(fake, token: () => "wrong");
      await expectLater(
        client.sendJson("GET", client.v2("/me")),
        throwsA(
          isA<ServerException>()
              .having((e) => e.status, "status", 401)
              .having((e) => e.isUnauthorized, "isUnauthorized", true)
              .having((e) => e.code, "code", "unauthorized")
              .having((e) => e.message, "message", "You need to log in."),
        ),
      );
    });

    test("reads Retry-After from a 429", () async {
      fake.addUser(email: "a@example.test");
      final token = fake.tokenFor("a@example.test");
      fake.failNext(
        429,
        code: "rate_limited",
        retryAfter: const Duration(seconds: 7),
      );
      final client = _client(fake, token: () => token);
      await expectLater(
        client.sendJson("GET", client.v2("/me")),
        throwsA(
          isA<ServerException>()
              .having(
                (e) => e.retryAfter,
                "retryAfter",
                const Duration(seconds: 7),
              )
              .having((e) => e.isTransient, "isTransient", true),
        ),
      );
    });

    test("reads an HTTP-date Retry-After", () {
      Duration? retryAfter(String value) => ServerClient.exceptionFor(
        ServerResponse(
          status: 429,
          headers: {"retry-after": value},
          body: const Stream.empty(),
        ),
        "GET",
        Uri.parse("https://fake.example.test/api/v2/me"),
      ).retryAfter;

      const days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
      const months = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun", //
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
      ];
      String two(int number) => number.toString().padLeft(2, "0");
      String format(DateTime t) =>
          "${days[t.weekday - 1]}, ${two(t.day)} ${months[t.month - 1]} "
          "${t.year} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} GMT";

      final future = DateTime.now().toUtc().add(const Duration(hours: 1));
      final wait = retryAfter(format(future))!;
      expect(wait, greaterThan(const Duration(minutes: 59)));
      expect(wait, lessThanOrEqualTo(const Duration(hours: 1)));
      expect(
        retryAfter("Wed, 21 Oct 2015 07:28:00 GMT"),
        Duration.zero,
        reason: "a date in the past means retry now",
      );
      expect(retryAfter("soon"), isNull);
      expect(retryAfter("12"), const Duration(seconds: 12));
    });

    test("an offline server is status 0", () async {
      fake.offline = true;
      final client = _client(fake);
      await expectLater(
        client.sendJson("GET", client.v1("/friends")),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 0)),
      );
    });

    test("a 2xx that isn't JSON throws, an empty one doesn't", () async {
      final page = _client(_StaticTransport(200, "<html>Toxen</html>"));
      await expectLater(
        page.sendJson("GET", page.v2("/me")),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 200)),
      );
      final empty = _client(_StaticTransport(204, ""));
      final answer = await empty.sendJson("DELETE", empty.v1("/x"));
      expect(answer.body, isNull);
    });

    test(
      "a refused status in `expected` answers instead of throwing",
      () async {
        final client = _client(fake);
        final answer = await client.sendJson(
          "POST",
          client.v1("/login"),
          json: {"email": "nobody@example.test", "password": "x"},
          expected: {401},
        );
        expect(answer.status, 401);
        expect(answer.object["error"], isA<String>());
      },
    );
  });

  group("Account", () {
    late FakeSyncServer fake;
    late ServerClient client;
    late MemorySecretStore secrets;
    late List<User?> changes;
    late List<String> ended;
    late List<StreamSubscription<Object?>> subscriptions;

    Future<void> init() => Account.init(client: client, secrets: secrets);

    setUp(() async {
      Account.reset();
      fake = FakeSyncServer();
      fake.addUser(email: "alice@example.test", name: "Alice");
      client = _client(fake);
      secrets = MemorySecretStore();
      changes = [];
      ended = [];
      subscriptions = [
        Account.events.changed.listen(changes.add),
        Account.events.sessionEnded.listen(ended.add),
      ];
      await init();
    });

    tearDown(() async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      Account.reset();
    });

    test("starts logged out", () {
      expect(Account.isLoggedIn, isFalse);
      expect(Account.token, isNull);
    });

    test("login stores the session and announces the user", () async {
      final result = await Account.login(" alice@example.test ", "password");
      expect(result, isA<Success<User>>());
      expect(Account.user?.name, "Alice");
      expect(Account.token, startsWith("fake-token-"));
      await pumpEventQueue();
      expect(changes.map((user) => user?.email), ["alice@example.test"]);

      final stored = jsonDecode(
        (await secrets.read(Account.sessionKey))!,
      ) as Map<String, Object?>;
      expect(stored["token"], Account.token);
      expect(stored["server"], _server);
      expect((stored["user"]! as Map)["email"], "alice@example.test");
      expect((stored["user"]! as Map).containsKey("token"), isFalse);
    });

    test("later requests carry the token", () async {
      await Account.login("alice@example.test", "password");
      final answer = await client.sendJson("GET", client.v1("/authenticated"));
      expect(answer.object["email"], "alice@example.test");
      expect(fake.requests.last.device, "device-1");
    });

    test("a wrong password is a Failure with the server's sentence", () async {
      final result = await Account.login("alice@example.test", "nope");
      expect(result, isA<Failure<User>>());
      expect((result as Failure<User>).message, "Invalid email or password.");
      expect(Account.isLoggedIn, isFalse);
      expect(changes, isEmpty);
      expect(await secrets.read(Account.sessionKey), isNull);
    });

    test("blank fields never reach the server", () async {
      final result = await Account.login("", "");
      expect(result, isA<Failure<User>>());
      expect(fake.requests, isEmpty);
    });

    test("an unreachable server says so", () async {
      fake.offline = true;
      final result = await Account.login("alice@example.test", "password");
      expect(
        (result as Failure<User>).message,
        startsWith("Could not reach the Toxen server"),
      );
      fake.offline = false;
      fake.failNext(503);
      final bad = await Account.login("alice@example.test", "password");
      expect(
        (bad as Failure<User>).message,
        startsWith("Could not reach the Toxen server"),
      );
    });

    test("register logs in, a taken email is refused", () async {
      final result = await Account.register(
        "Bob",
        "bob@example.test",
        "secret",
      );
      expect(result, isA<Success<User>>());
      expect(Account.user?.email, "bob@example.test");
      expect(fake.idOf("bob@example.test"), isNotNull);

      final again = await Account.register("Bob", "bob@example.test", "secret");
      expect(
        (again as Failure<User>).message,
        "That email is already registered.",
      );
    });

    test("logout forgets the session and the server drops the token", () async {
      await Account.login("alice@example.test", "password");
      final token = Account.token!;
      await Account.logout();
      expect(Account.isLoggedIn, isFalse);
      expect(Account.token, isNull);
      expect(await secrets.read(Account.sessionKey), isNull);
      expect(fake.userIdOf(token), isNull);
      await pumpEventQueue();
      expect(changes.last, isNull);
    });

    test("logout works while offline", () async {
      await Account.login("alice@example.test", "password");
      fake.offline = true;
      await Account.logout();
      expect(Account.isLoggedIn, isFalse);
      expect(await secrets.read(Account.sessionKey), isNull);
    });

    test("init restores the stored session without the network", () async {
      await Account.login("alice@example.test", "password");
      final token = Account.token;
      fake.offline = true;
      await init();
      expect(Account.user?.email, "alice@example.test");
      expect(Account.token, token);
    });

    test("init drops a session of another server and a broken one", () async {
      await Account.login("alice@example.test", "password");
      client = _client(fake, server: () => "https://other.example.test/api");
      await init();
      expect(Account.isLoggedIn, isFalse);
      expect(await secrets.read(Account.sessionKey), isNull);

      await secrets.write(Account.sessionKey, "{not json");
      client = _client(fake);
      await init();
      expect(Account.isLoggedIn, isFalse);
      expect(await secrets.read(Account.sessionKey), isNull);
    });

    test("refresh keeps the cached user while offline or on a 5xx", () async {
      await Account.login("alice@example.test", "password");
      fake.offline = true;
      expect((await Account.refresh())?.email, "alice@example.test");
      fake.offline = false;
      fake.failNext(500);
      expect((await Account.refresh())?.email, "alice@example.test");
      expect(Account.isLoggedIn, isTrue);
      expect(ended, isEmpty);
    });

    test("a 401 on refresh ends the session", () async {
      await Account.login("alice@example.test", "password");
      await client.sendJson("GET", client.v1("/logout"));
      expect(await Account.refresh(), isNull);
      await pumpEventQueue();
      expect(Account.isLoggedIn, isFalse);
      expect(ended, hasLength(1));
      expect(changes.last, isNull);
      expect(await secrets.read(Account.sessionKey), isNull);
    });

    test("refresh updates the user", () async {
      await Account.login("alice@example.test", "password");
      fake.setQuota("alice@example.test", 5);
      final user = await Account.refresh();
      expect(user?.storageQuota, 5);
      expect(Account.user?.storageQuota, 5);
    });

    test("a memory store is reported as not persistent", () {
      expect(Account.isSessionPersistent, isFalse);
    });
  });

  group("FriendsApi", () {
    test("request, list, accept and remove between two accounts", () async {
      final fake = FakeSyncServer()
        ..addUser(email: "alice@example.test", name: "Alice")
        ..addUser(email: "bob@example.test", name: "Bob");
      final aliceToken = fake.tokenFor("alice@example.test");
      final bobToken = fake.tokenFor("bob@example.test");
      final alice = FriendsApi(_client(fake, token: () => aliceToken));
      final bob = FriendsApi(_client(fake, token: () => bobToken));

      final sent = await alice.sendRequest("bob@example.test");
      expect(sent.status.json, "pending");
      expect(sent.addressee.name, "Bob");
      expect((await bob.list()).pending, hasLength(1));
      expect((await alice.list()).friends, isEmpty);

      await expectLater(
        bob.sendRequest("alice@example.test"),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            "message",
            "There is a friend request or friendship already.",
          ),
        ),
      );
      await expectLater(
        alice.accept(sent.id),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 403)),
      );

      final accepted = await bob.accept(sent.id);
      expect(accepted.status.json, "accepted");
      final list = await alice.list();
      expect(
        list.friends.single.other(fake.idOf("alice@example.test")!).name,
        "Bob",
      );
      expect(list.pending, isEmpty);

      await alice.remove(fake.idOf("bob@example.test")!);
      expect((await bob.list()).friends, isEmpty);
    });

    test("decline removes the request, unknown emails are refused", () async {
      final fake = FakeSyncServer()
        ..addUser(email: "alice@example.test")
        ..addUser(email: "bob@example.test");
      final alice = FriendsApi(
        _client(fake, token: () => fake.tokenFor("alice@example.test")),
      );
      final bobToken = fake.tokenFor("bob@example.test");
      final bob = FriendsApi(_client(fake, token: () => bobToken));
      final sent = await alice.sendRequest("bob@example.test");
      await bob.decline(sent.id);
      expect((await bob.list()).pending, isEmpty);
      await expectLater(
        alice.sendRequest("nobody@example.test"),
        throwsA(isA<ServerException>().having((e) => e.status, "status", 404)),
      );
    });

    test("the server emits friend events for the sockets", () async {
      final fake = FakeSyncServer()
        ..addUser(email: "alice@example.test")
        ..addUser(email: "bob@example.test");
      final events = <String>[];
      final subscription = fake.events.listen(
        (e) => events.add("${e.userId}:${e.name}"),
      );
      final aliceToken = fake.tokenFor("alice@example.test");
      final bobToken = fake.tokenFor("bob@example.test");
      final sent = await FriendsApi(_client(fake, token: () => aliceToken))
          .sendRequest("bob@example.test");
      await FriendsApi(_client(fake, token: () => bobToken)).accept(sent.id);
      await subscription.cancel();
      expect(events, ["2:friend_request", "1:friend_accepted"]);
    });
  });

  group("createCheckout", () {
    test(
      "returns the checkout URL, the tier arrives with the webhook",
      () async {
        final fake = FakeSyncServer()..addUser(email: "alice@example.test");
        final token = fake.tokenFor("alice@example.test");
        final client = _client(fake, token: () => token);
        final url = await createCheckout(client, StorageTier.pro);
        expect(url.scheme, "https");
        expect(url.queryParameters["tier"], "pro");
        fake.completeCheckout("alice@example.test", StorageTier.pro);
        final me = await client.sendJson("GET", client.v2("/me"));
        expect(me.object["tier"], "pro");
        expect(me.object["storageQuota"], StorageTier.pro.quotaBytes);
      },
    );

    test("a refused tier throws the server's sentence", () async {
      final fake = FakeSyncServer()..addUser(email: "alice@example.test");
      final token = fake.tokenFor("alice@example.test");
      final client = _client(fake, token: () => token);
      await expectLater(
        createCheckout(client, StorageTier.free),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            "message",
            "Choose a paid tier.",
          ),
        ),
      );
    });

    test("an answer without a usable URL throws", () async {
      final client = _client(
        _StaticTransport(200, '{"checkoutUrl":"javascript:x"}'),
      );
      await expectLater(
        createCheckout(client, StorageTier.basic),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group("HttpServerTransport", () {
    test(
      "streams the body with its length and lower-cases the headers",
      () async {
        late http.BaseRequest seen;
        late List<int> sent;
        final transport = HttpServerTransport(
          client: http_testing.MockClient.streaming((request, body) async {
            seen = request;
            sent = await body.expand((chunk) => chunk).toList();
            return http.StreamedResponse(
              Stream.value(utf8.encode('{"ok":true}')),
              201,
              headers: {
                "Content-Type": "application/json",
                "X-Toxen-Blob-Size": "5",
              },
              reasonPhrase: "Created",
            );
          }),
        );
        final payload = utf8.encode("hello");
        final response = await transport.send(
          ServerRequest(
            "PUT",
            Uri.parse("$_server/v2/blobs/abc"),
            headers: {"Authorization": "Bearer t"},
            body: ServerStreamBody(
              () => Stream.value(payload),
              length: payload.length,
            ),
          ),
        );
        expect(seen.method, "PUT");
        expect(seen.contentLength, 5);
        expect(seen.headers["Authorization"], "Bearer t");
        expect(seen.headers["Content-Type"], "application/octet-stream");
        expect(utf8.decode(sent), "hello");
        expect(response.status, 201);
        expect(response.reasonPhrase, "Created");
        expect(response.headers["x-toxen-blob-size"], "5");
        expect(await response.readText(), '{"ok":true}');
      },
    );

    test("a refused connection is a ServerException with status 0", () async {
      final transport = HttpServerTransport(
        client: http_testing.MockClient((_) async {
          throw http.ClientException("Connection refused");
        }),
      );
      await expectLater(
        transport.send(ServerRequest("GET", Uri.parse("$_server/friends"))),
        throwsA(
          isA<ServerException>()
              .having((e) => e.status, "status", 0)
              .having(
                (e) => e.message,
                "message",
                contains("Connection refused"),
              ),
        ),
      );
    });
  });

  group("SecureSecretStore", () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test("falls back to memory when the keychain isn't there", () async {
      // No platform plugin in a unit test: every call throws, which is what a
      // Linux without a Secret Service looks like.
      final store = SecureSecretStore();
      expect(store.isPersistent, isTrue);
      await store.write("session", "value");
      expect(store.isPersistent, isFalse);
      expect(await store.read("session"), "value");
      await store.delete("session");
      expect(await store.read("session"), isNull);
    });

    test("a refused delete leaves a tombstone, not the session", () async {
      final keychain = _Keychain();
      final store = SecureSecretStore(storage: keychain);
      await store.write("session", "token");
      keychain.refuseDeletes = true;
      await store.delete("session");
      expect(keychain.values["toxen4.session"], isNot("token"));
      expect(await store.read("session"), isNull);
      // The next start reads the keychain afresh
      expect(
        await SecureSecretStore(storage: keychain).read("session"),
        isNull,
      );
    });
  });

  group("ServerClient timeouts", () {
    ServerClient stalled(Future<ServerResponse> Function() answer) =>
        ServerClient(
          transport: _ManualTransport(answer),
          readServer: () => "https://example.test/api",
          readToken: () => null,
          readDeviceId: () => null,
          clientId: "toxen4/test",
          idleTimeout: const Duration(milliseconds: 50),
        );

    test("a server that never answers fails after the idle timeout", () async {
      final client = stalled(() => Completer<ServerResponse>().future);
      await expectLater(
        client.send("GET", Uri.parse("https://example.test/api/x")),
        throwsA(
          isA<ServerException>().having(
            (error) => error.message,
            "message",
            contains("stopped answering"),
          ),
        ),
      );
    });

    test("a body that stalls fails instead of hanging", () async {
      final body = StreamController<List<int>>();
      final client = stalled(
        () async =>
            ServerResponse(status: 200, headers: const {}, body: body.stream),
      );
      final response = await client.send(
        "GET",
        Uri.parse("https://example.test/api/x"),
      );
      body.add([1]);
      await expectLater(
        response.body.toList(),
        throwsA(isA<ServerException>()),
      );
      await body.close();
    });

    test("an abort cancels a request the server holds", () async {
      final client = stalled(() => Completer<ServerResponse>().future);
      final abort = Completer<void>();
      final sending = client.send(
        "GET",
        Uri.parse("https://example.test/api/x"),
        abort: abort.future,
      );
      abort.complete();
      await expectLater(sending, throwsA(isA<ServerException>()));
    });
  });
}

/// A keychain in memory that can refuse deletes.
final class _Keychain implements FlutterSecureStorage {
  final values = <String, String>{};
  bool refuseDeletes = false;

  @override
  Object? noSuchMethod(Invocation invocation) {
    final key = invocation.namedArguments[#key] as String;
    switch (invocation.memberName) {
      case #read:
        return Future<String?>.value(values[key]);
      case #write:
        values[key] = invocation.namedArguments[#value] as String;
        return Future<void>.value();
      case #delete:
        if (refuseDeletes) {
          return Future<void>.error(StateError("The keyring is locked."));
        }
        values.remove(key);
        return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

/// A transport that answers with [answer], ignoring the abort.
final class _ManualTransport implements ServerTransport {
  _ManualTransport(this.answer);

  final Future<ServerResponse> Function() answer;

  @override
  Future<ServerResponse> send(ServerRequest request) => answer();

  @override
  void close() {}
}
