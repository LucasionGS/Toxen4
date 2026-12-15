import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/admin/admin_controller.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "admin_test_support.dart";

void main() {
  group("AdminController", () {
    test("starts locked and unlocks with the password", () async {
      final (fake, api) = adminFixture();
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      expect(controller.isUnlocked, isFalse);

      final unlocked = await controller.unlock(fake.password);
      expect(unlocked, isTrue);
      expect(controller.isUnlocked, isTrue);
      expect(controller.unlockError, isNull);
      expect(controller.page, AdminPage.dashboard);
    });

    test("a wrong password says so and stays locked", () async {
      final (_, api) = adminFixture();
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);

      expect(await controller.unlock("nope"), isFalse);
      expect(controller.isUnlocked, isFalse);
      expect(controller.unlockError, "Wrong password. Try again.");
      expect(await controller.unlock(""), isFalse);
      expect(controller.unlockError, "Enter your password.");
    });

    test("says how long to wait when rate limited", () async {
      final (fake, api) = adminFixture();
      fake.rateLimitAfter = 0;
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);

      await controller.unlock(fake.password);
      expect(
        controller.unlockError,
        "Too many attempts. Try again in 10 minutes.",
      );
    });

    test("adminUnlockMessage covers the codes", () async {
      ServerException error(String code, {int status = 401, Duration? wait}) =>
          ServerException(
            "Server text.",
            status: status,
            code: code,
            retryAfter: wait,
          );
      expect(
        adminUnlockMessage(error("admin_required", status: 403)),
        "This account doesn't have the admin role.",
      );
      expect(
        adminUnlockMessage(error("rate_limited", status: 429)),
        "Too many attempts. Try again later.",
      );
      expect(
        adminUnlockMessage(
          error("rate_limited", status: 429, wait: const Duration(seconds: 30)),
        ),
        "Too many attempts. Try again in 1 minute.",
      );
      expect(
        adminUnlockMessage(
          const ServerException(
            "Cannot POST /api/v3/admin/session",
            status: 404,
          ),
        ),
        "This server doesn't have the admin tools yet. They need the new "
        "Toxen server.",
      );
      expect(
        adminUnlockMessage(error("not_found", status: 404)),
        "Server text.",
      );
      expect(
        adminUnlockMessage(const ServerException("Gone.")),
        startsWith("Could not reach the Toxen server."),
      );
      expect(
        adminUnlockMessage(error("internal", status: 500)),
        "Server text.",
      );
    });

    test("lock ends the session without a notice", () async {
      final (fake, api) = adminFixture();
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      await controller.unlock(fake.password);
      controller.selectPage(AdminPage.users);

      await controller.lock();
      expect(controller.isUnlocked, isFalse);
      expect(controller.notice, isNull);
      expect(fake.requests.last.method, "DELETE");
      // Unlocking again starts on the dashboard
      await controller.unlock(fake.password);
      expect(controller.page, AdminPage.dashboard);
    });

    // Real time: the server's session lasts one second here
    test("locks itself when the session times out", () async {
      final (fake, api) = adminFixture();
      fake.idleTimeoutSeconds = 1;
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      await controller.unlock(fake.password);
      expect(controller.isUnlocked, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(controller.isUnlocked, isFalse);
      expect(api.isUnlocked, isFalse);
      expect(controller.notice, startsWith("The admin session timed out."));
    });

    test("use slides the timeout", () async {
      final (fake, api) = adminFixture();
      fake.idleTimeoutSeconds = 1;
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      await controller.unlock(fake.password);

      await Future<void>.delayed(const Duration(milliseconds: 600));
      await api.stats();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(controller.isUnlocked, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(controller.isUnlocked, isFalse);
    });

    test("locks when the server ends the session", () async {
      final (fake, api) = adminFixture();
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      await controller.unlock(fake.password);

      fake.expireSession();
      await expectLater(api.stats(), throwsA(isA<ServerException>()));
      expect(controller.isUnlocked, isFalse);
      expect(
        controller.notice,
        "The admin session ended. Enter your password to continue.",
      );
      // Entering the password clears the notice
      await controller.unlock(fake.password);
      expect(controller.notice, isNull);
    });

    test("locks when the account logs out", () async {
      final (fake, api) = adminFixture();
      final controller = AdminController(api: api);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      await controller.unlock(fake.password);

      api.lock();
      expect(controller.isUnlocked, isFalse);
    });

    test("a session that ran out while away is locked on return", () async {
      var now = DateTime.utc(2026, 12, 15, 12);
      final (fake, api) = adminFixture(clock: () => now);
      await api.openSession(fake.password);
      now = now.add(const Duration(hours: 1));

      final controller = AdminController(api: api, clock: () => now);
      addTearDown(controller.dispose);
      addTearDown(api.dispose);
      expect(controller.isUnlocked, isFalse);
      expect(api.isUnlocked, isFalse);
    });
  });
}
