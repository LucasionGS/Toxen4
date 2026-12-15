import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/server/admin_api.dart";
import "package:toxen/toxen/server/admin_types.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/server/user.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../fakes/fake_admin_server.dart";

const _server = "https://fake.example.test/api";

ServerClient _client(FakeAdminServer fake) => ServerClient(
  transport: fake,
  readServer: () => _server,
  readToken: () => fake.userToken,
  readDeviceId: () => "device-1",
  clientId: ServerConfig.clientId("0.0.0-test"),
);

Future<ServerException> _failure(Future<Object?> call) async {
  try {
    await call;
  } on ServerException catch (error) {
    return error;
  }
  fail("The call should have failed.");
}

void main() {
  late FakeAdminServer fake;
  late AdminApi api;
  var now = DateTime.utc(2026, 12, 15, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 15, 12);
    fake = FakeAdminServer(clock: () => now);
    fake.addUser(id: 1, username: "Mira", roles: const ["admin"]);
    fake.addUser(id: 2, username: "Rowan");
    api = AdminApi(_client(fake), clock: () => now);
  });

  tearDown(() => api.dispose());

  group("session", () {
    test(
      "opening sends the password and the bearer token, not a session",
      () async {
        final session = await api.openSession(fake.password);
        final request = fake.requests.single;
        expect(request.method, "POST");
        expect(request.route, "/session");
        expect(request.body, {"password": fake.password});
        expect(request.request.headers["Authorization"], "Bearer user-token");
        expect(request.session, isNull);
        expect(session.token, fake.sessionToken);
        expect(api.session.value, same(session));
        expect(api.isUnlocked, isTrue);
      },
    );

    test("every later call carries the session header", () async {
      await api.openSession(fake.password);
      await api.stats();
      await api.users();
      await api.audit();
      final sent = fake.requests.skip(1).map((request) => request.session);
      expect(sent, everyElement(fake.sessionToken));
      expect(
        fake.requests
            .skip(1)
            .first
            .request
            .headers[ServerConfig.adminSessionHeader],
        fake.sessionToken,
      );
    });

    test("a call without a session fails without a request", () async {
      final error = await _failure(api.stats());
      expect(error.adminCode, AdminErrorCode.adminSessionRequired);
      expect(error.endsAdminSession, isTrue);
      expect(fake.requests, isEmpty);
    });

    test("the session is in memory only", () async {
      await api.openSession(fake.password);
      final token = fake.sessionToken!;
      // A second API over the same client knows nothing of it
      final other = AdminApi(_client(fake));
      addTearDown(other.dispose);
      expect(other.session.value, isNull);
      expect(await _failure(other.stats()), isA<ServerException>());
      // The token isn't printable by accident either
      expect("${api.session.value}", isNot(contains(token)));
    });

    test(
      "a wrong password stays locked and maps to invalid_password",
      () async {
        final error = await _failure(api.openSession("nope"));
        expect(error.status, 401);
        expect(error.adminCode, AdminErrorCode.invalidPassword);
        expect(error.endsAdminSession, isFalse);
        expect(error.message, "Wrong password.");
        expect(api.isUnlocked, isFalse);
      },
    );

    test(
      "too many wrong passwords answer rate_limited with Retry-After",
      () async {
        fake.rateLimitAfter = 1;
        await _failure(api.openSession("nope"));
        final error = await _failure(api.openSession(fake.password));
        expect(error.adminCode, AdminErrorCode.rateLimited);
        expect(error.retryAfter, const Duration(minutes: 10));
        expect(api.isUnlocked, isFalse);
      },
    );

    test("admin_session_expired clears the session and notifies", () async {
      await api.openSession(fake.password);
      final seen = <bool>[];
      api.session.addListener(() => seen.add(api.isUnlocked));
      fake.expireSession();
      final error = await _failure(api.users());
      expect(error.adminCode, AdminErrorCode.adminSessionExpired);
      expect(api.session.value, isNull);
      expect(seen.last, isFalse);
      // The next call doesn't even reach the server
      final before = fake.requests.length;
      await _failure(api.users());
      expect(fake.requests.length, before);
    });

    test("an error that isn't about the session keeps it", () async {
      await api.openSession(fake.password);
      final error = await _failure(api.user(99));
      expect(error.status, 404);
      expect(error.adminCode, AdminErrorCode.notFound);
      expect(api.isUnlocked, isTrue);
      fake.failNext();
      final broken = await _failure(api.stats());
      expect(broken.status, 500);
      expect(broken.adminCode, isNull);
      expect(api.isUnlocked, isTrue);
    });

    test("a late expiry answer doesn't lock a newer session", () async {
      await api.openSession(fake.password);
      final stale = fake.sessionToken!;
      fake.expireSession();
      final lateFailure = _failure(api.stats());
      api.lock();
      await api.openSession(fake.password);
      final fresh = api.session.value!;
      expect(fresh.token, isNot(stale));
      expect((await lateFailure).endsAdminSession, isTrue);
      expect(api.session.value, same(fresh));
    });

    test("closeSession tells the server and locks", () async {
      await api.openSession(fake.password);
      await api.closeSession();
      expect(fake.requests.last.method, "DELETE");
      expect(fake.requests.last.route, "/session");
      expect(api.isUnlocked, isFalse);
    });

    test("closeSession locks even when the server can't be reached", () async {
      await api.openSession(fake.password);
      fake.failNext();
      await api.closeSession();
      expect(api.isUnlocked, isFalse);
    });

    test("refreshSession slides the expiry and keeps the token", () async {
      final opened = await api.openSession(fake.password);
      now = now.add(const Duration(minutes: 5));
      final fresh = await api.refreshSession();
      expect(fresh.token, opened.token);
      expect(fresh.expiresAt.isAfter(opened.expiresAt), isTrue);
      expect(api.session.value?.expiresAt, fresh.expiresAt);
    });

    test("each call slides the expiry, never past the maximum", () async {
      final opened = await api.openSession(fake.password);
      now = now.add(const Duration(minutes: 10));
      await api.stats();
      expect(
        api.session.value!.expiresAt,
        now.add(const Duration(minutes: 15)),
      );
      now = opened.maxExpiresAt.subtract(const Duration(minutes: 1));
      await api.stats();
      expect(api.session.value!.expiresAt, opened.maxExpiresAt);
    });

    test("an account change locks", () async {
      final changes = StreamController<User?>.broadcast(sync: true);
      addTearDown(changes.close);
      final linked = AdminApi(_client(fake), accountChanges: changes.stream);
      addTearDown(linked.dispose);
      await linked.openSession(fake.password);
      changes.add(null);
      expect(linked.isUnlocked, isFalse);
    });
  });

  group("routes", () {
    setUp(() async {
      fake.addExtension(id: 7, name: "Neon Pack");
      fake.addExtension(id: 8, name: "Old Pack", status: "approved");
      await api.openSession(fake.password);
      fake.requests.clear();
    });

    test("stats and audit are read", () async {
      fake.stats = {...fake.stats, "totalUsers": 2, "diskTotalBytes": 100};
      fake.addAudit(action: "user.roles", target: "user:2");
      expect((await api.stats()).totalUsers, 2);
      final page = await api.audit(limit: 10);
      expect(page.total, 1);
      expect(page.entries.single.action, "user.roles");
      expect(fake.requests.last.query, {"offset": "0", "limit": "10"});
    });

    test("users searches, pages and keeps limit and offset in range", () async {
      final page = await api.users(search: "  row ", offset: 0, limit: 500);
      expect(page.users.map((user) => user.username), ["Rowan"]);
      expect(page.total, 1);
      expect(fake.requests.last.query, {
        "search": "row",
        "offset": "0",
        "limit": "200",
      });
      await api.users(offset: -5, limit: 0);
      expect(fake.requests.last.query, {"offset": "0", "limit": "1"});
      await api.users(search: "  ");
      expect(fake.requests.last.query.containsKey("search"), isFalse);
    });

    test("user changes send the documented bodies", () async {
      var user = await api.setRoles(2, ["admin", "beta"]);
      expect(user.roles, ["admin", "beta"]);
      expect(fake.requests.last.body, {
        "roles": ["admin", "beta"],
      });
      user = await api.setQuota(2, 5);
      expect(user.storageQuotaOverride, 5 << 30);
      expect(fake.requests.last.body, {"quotaGb": 5});
      user = await api.setQuota(2, null);
      expect(user.storageQuotaOverride, isNull);
      expect(fake.requests.last.body, {"quotaGb": null});
      user = await api.grantPremium(2, days: 0, tier: "pro");
      expect(user.premium, isTrue);
      expect(user.subscription?.tier, "pro");
      expect(fake.requests.last.body, {"days": 0, "tier": "pro"});
      await api.grantPremium(2, days: 30);
      expect(fake.requests.last.body, {"days": 30});
      user = await api.revokePremium(2);
      expect(user.premium, isFalse);
      expect(fake.requests.last.method, "DELETE");
    });

    test("resetPassword and deleteUser answer with no body", () async {
      await api.resetPassword(2, "long enough");
      expect(fake.requests.last.route, "/users/2/password");
      expect(fake.requests.last.body, {"newPassword": "long enough"});
      final short = await _failure(api.resetPassword(2, "short"));
      expect(short.adminCode, AdminErrorCode.invalidRequest);
      await api.deleteUser(2);
      expect(fake.users.map((user) => user["id"]), [1]);
      final gone = await _failure(api.deleteUser(2));
      expect(gone.status, 404);
    });

    test("extensions are listed by status and moderated", () async {
      expect((await api.extensions()).map((e) => e.name), ["Neon Pack"]);
      expect(fake.requests.last.query["status"], "pending");
      expect((await api.extensions(status: "all")).length, 2);
      expect((await api.extensions(status: "all", search: "old")).single.id, 8);

      var extension = await api.approveExtension(7);
      expect(extension.status, AdminExtensionStatus.approved);
      extension = await api.rejectExtension(7, reason: "  Too loud  ");
      expect(extension.status, AdminExtensionStatus.rejected);
      expect(extension.rejectionReason, "Too loud");
      expect(fake.requests.last.body, {"reason": "Too loud"});
      await api.rejectExtension(7);
      expect(fake.requests.last.body, isEmpty);
      extension = await api.revokeExtension(8);
      expect(extension.id, 8);
      await api.deleteExtension(8);
      expect(fake.extensions.map((e) => e["id"]), [7]);
    });

    test("downloadExtension returns the zip bytes", () async {
      final bytes = await api.downloadExtension(7);
      expect(bytes.take(2), [0x50, 0x4b]);
      expect(fake.requests.last.session, fake.sessionToken);
      final missing = await _failure(api.downloadExtension(99));
      expect(missing.status, 404);
      expect(missing.adminCode, AdminErrorCode.notFound);
    });

    test("a download after the session ended locks", () async {
      fake.expireSession();
      final error = await _failure(api.downloadExtension(7));
      expect(error.adminCode, AdminErrorCode.adminSessionExpired);
      expect(api.isUnlocked, isFalse);
    });
  });

  group("types", () {
    test("AdminErrorCode reads known codes and ignores others", () {
      expect(
        AdminErrorCode.fromJson("admin_session_expired"),
        AdminErrorCode.adminSessionExpired,
      );
      expect(AdminErrorCode.fromJson("something_new"), isNull);
      expect(AdminErrorCode.fromJson(null), isNull);
      expect(AdminErrorCode.adminSessionRequired.endsSession, isTrue);
      expect(AdminErrorCode.invalidPassword.endsSession, isFalse);
    });

    test("a bad answer names the field", () {
      expect(
        () => AdminStats.fromJson({"totalUsers": "many"}),
        throwsA(
          isA<SyncException>().having(
            (error) => error.message,
            "message",
            contains("AdminStats.totalUsers"),
          ),
        ),
      );
    });

    test("a user reads its subscription leniently", () {
      final json = {
        "id": 3,
        "username": "Ines",
        "email": "ines@example.test",
        "roles": ["admin"],
        "storageQuota": 1,
        "storageQuotaOverride": null,
        "usedStorage": 0,
        "trackCount": 2,
        "createdAt": "2026-03-04T09:30:00.000Z",
        "premium": true,
        "subscription": {
          "plan": "premium",
          "tier": "pro",
          "active": true,
          "expiresAt": "2027-01-01T00:00:00.000Z",
          "paddle": {"id": "sub_1"},
        },
      };
      final user = AdminUser.fromJson(json);
      expect(user.isAdmin, isTrue);
      expect(user.subscription?.hasPaddle, isTrue);
      expect(user.subscription?.expiresAt?.year, 2027);
    });

    test("a session answer without a token is refused", () {
      expect(
        () => AdminSession.fromJson({
          "expiresAt": "2026-12-15T12:15:00.000Z",
          "idleTimeoutSeconds": 900,
          "maxExpiresAt": "2026-12-15T20:00:00.000Z",
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });
}
