import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/admin/admin_audit_page.dart";
import "package:toxen/components/admin/admin_extensions_page.dart";
import "package:toxen/components/admin/admin_users_page.dart";
import "package:toxen/toxen/server/admin_api.dart";

import "../../fakes/fake_admin_server.dart";
import "admin_test_support.dart";
import "admin_widget_support.dart";

void main() {
  late FakeAdminServer fake;
  late AdminApi api;

  setUp(() {
    final fixture = adminFixture(userCount: 5);
    fake = fixture.$1;
    api = fixture.$2;
  });

  tearDown(() => api.dispose());

  Iterable<String> requestLog() =>
      fake.requests.map((request) => "${request.method} ${request.route}");

  group("AdminUsersPage", () {
    testWidgets("lists, searches and pages", (tester) async {
      await tester.runAsync(() async {
        await api.openSession(fake.password);
        useTallWindow(tester);
        await pumpPage(tester, AdminUsersPage(api: api, pageSize: 2));
        await settle(tester);
        expect(find.text("Mira"), findsOneWidget);
        expect(find.text("User 2"), findsOneWidget);
        expect(find.text("User 3"), findsNothing);
        expect(find.text("1–2 of 5"), findsOneWidget);

        await tapText(tester, find.text("Next"));
        expect(find.text("User 3"), findsOneWidget);
        expect(find.text("User 4"), findsOneWidget);
        expect(find.text("3–4 of 5"), findsOneWidget);
        expect(fake.requests.last.query["offset"], "2");

        await tapText(tester, find.text("Next"));
        expect(find.text("5–5 of 5"), findsOneWidget);
        await tapText(tester, find.text("Previous"));
        expect(find.text("3–4 of 5"), findsOneWidget);

        await tester.enterText(find.byType(EditableText), "user 5");
        await Future<void>.delayed(const Duration(milliseconds: 450));
        await settle(tester);
        expect(find.text("User 5"), findsOneWidget);
        expect(find.text("User 4"), findsNothing);
        expect(find.text("1–1 of 1"), findsOneWidget);
        expect(fake.requests.last.query["search"], "user 5");
        expect(fake.requests.last.query["offset"], "0");

        await tester.enterText(find.byType(EditableText), "zzz");
        await Future<void>.delayed(const Duration(milliseconds: 450));
        await settle(tester);
        expect(find.text("No users found."), findsOneWidget);
      });
    });

    testWidgets("shows a retry when loading fails", (tester) async {
      await tester.runAsync(() async {
        await api.openSession(fake.password);
        fake.failNext();
        useTallWindow(tester);
        await pumpPage(tester, AdminUsersPage(api: api));
        await settle(tester);
        expect(find.text("Couldn't load this"), findsOneWidget);
        await tapText(tester, find.text("Retry"));
        expect(find.text("Mira"), findsOneWidget);
      });
    });
  });

  group("user dialog", () {
    Future<void> openUser(WidgetTester tester, String name) async {
      await api.openSession(fake.password);
      useTallWindow(tester);
      await pumpPage(tester, AdminUsersPage(api: api, selfId: 1));
      await settle(tester);
      await tapText(tester, find.text(name));
      fake.requests.clear();
    }

    testWidgets("deleting asks first and cancel sends nothing", (tester) async {
      await tester.runAsync(() async {
        await openUser(tester, "User 2");
        await tapText(tester, find.text("Delete account"));
        expect(find.text("Delete User 2?"), findsOneWidget);
        expect(requestLog(), isEmpty);

        await tapText(tester, find.text("Cancel"));
        expect(find.text("Delete User 2?"), findsNothing);
        expect(requestLog(), isEmpty);
        expect(fake.users.length, 5);
      });
    });

    testWidgets("confirming deletes the user and closes the dialog", (
      tester,
    ) async {
      await tester.runAsync(() async {
        await openUser(tester, "User 2");
        await tapText(tester, find.text("Delete account"));
        await tapText(tester, find.text("Delete account").last);
        expect(requestLog(), contains("DELETE /users/2"));
        expect(fake.users.any((user) => user["id"] == 2), isFalse);
        expect(find.text("User 2"), findsNothing);
      });
    });

    testWidgets("your own account can't be deleted or demoted", (tester) async {
      await tester.runAsync(() async {
        await openUser(tester, "Mira");
        await tester.ensureVisible(find.text("Delete account"));
        await tester.tap(find.text("Delete account"));
        await settle(tester);
        expect(find.text("Delete Mira?"), findsNothing);
        expect(
          find.text("You can't remove your own admin role."),
          findsOneWidget,
        );
        expect(requestLog(), isEmpty);
      });
    });

    testWidgets("revoking premium asks first", (tester) async {
      await tester.runAsync(() async {
        fake.users[2]["premium"] = true;
        await openUser(tester, "User 3");
        await tapText(tester, find.text("Revoke premium"));
        expect(find.text("Revoke premium?"), findsOneWidget);
        expect(requestLog(), isEmpty);
        await tapText(tester, find.text("Revoke premium").last);
        expect(requestLog(), contains("DELETE /users/3/premium"));
        expect(fake.users[2]["premium"], isFalse);
      });
    });

    testWidgets("resetting a password checks the length, then asks first", (
      tester,
    ) async {
      await tester.runAsync(() async {
        await openUser(tester, "User 2");
        final field = find.byType(EditableText).last;
        await tester.enterText(field, "short");
        await tapText(tester, find.text("Reset password"));
        expect(find.text("Reset password?"), findsNothing);
        expect(requestLog(), isEmpty);

        await tester.enterText(field, "long enough pw");
        await tapText(tester, find.text("Reset password"));
        expect(find.text("Reset password?"), findsOneWidget);
        expect(requestLog(), isEmpty);
        await tapText(tester, find.text("Reset password").last);
        expect(requestLog(), contains("PUT /users/2/password"));
        expect(fake.requests.last.body, {"newPassword": "long enough pw"});
      });
    });

    testWidgets("grant premium and quota need no confirmation", (tester) async {
      await tester.runAsync(() async {
        await openUser(tester, "User 2");
        await tapText(tester, find.text("Grant premium"));
        expect(requestLog(), contains("PUT /users/2/premium"));
        expect(fake.requests.last.body, {"days": 30, "tier": "basic"});
        expect(fake.users[1]["premium"], isTrue);

        // The first field is the page's search box
        final quota = find.byType(EditableText).at(1);
        await tester.enterText(quota, "7");
        await tapText(tester, find.text("Set quota"));
        expect(fake.requests.last.body, {"quotaGb": 7});
      });
    });

    testWidgets("the dialog closes when the session ends", (tester) async {
      await tester.runAsync(() async {
        await openUser(tester, "User 2");
        expect(find.text("Delete account"), findsOneWidget);
        api.lock();
        await settle(tester);
        expect(find.text("Delete account"), findsNothing);
      });
    });
  });

  group("AdminExtensionsPage", () {
    setUp(() {
      fake.addExtension(id: 1, name: "Neon Pack", description: "Neon colours.");
      fake.addExtension(id: 2, name: "Calm Pack", status: "approved");
      fake.addExtension(
        id: 3,
        name: "Bad Pack",
        status: "rejected",
        rejectionReason: "Crashes.",
      );
    });

    Future<void> openPage(WidgetTester tester) async {
      await api.openSession(fake.password);
      useTallWindow(tester);
      await pumpPage(
        tester,
        AdminExtensionsPage(
          api: api,
          saveFile: (name, bytes) async {
            saved = name;
            return true;
          },
        ),
      );
      await settle(tester);
      fake.requests.clear();
    }

    testWidgets("filters by status", (tester) async {
      await tester.runAsync(() async {
        await openPage(tester);
        expect(find.text("Neon Pack 1.0.0"), findsOneWidget);
        expect(find.text("Calm Pack 1.0.0"), findsNothing);
        await tapText(tester, find.text("Approved"));
        expect(find.text("Calm Pack 1.0.0"), findsOneWidget);
        await tapText(tester, find.text("Rejected"));
        expect(find.text("Rejected: Crashes."), findsOneWidget);
        await tapText(tester, find.text("All"));
        expect(find.textContaining("Pack 1.0.0"), findsNWidgets(3));
      });
    });

    testWidgets("approving needs no confirmation", (tester) async {
      await tester.runAsync(() async {
        await openPage(tester);
        await tapText(tester, find.text("Approve"));
        expect(requestLog(), contains("POST /extensions/1/approve"));
        expect(fake.extensions[0]["status"], "approved");
        expect(find.text("Neon Pack 1.0.0"), findsNothing);
      });
    });

    testWidgets("rejecting asks for a reason and can be cancelled", (
      tester,
    ) async {
      await tester.runAsync(() async {
        await openPage(tester);
        await tapText(tester, find.text("Reject"));
        expect(find.text("Reject Neon Pack?"), findsOneWidget);
        await tapText(tester, find.text("Cancel"));
        expect(requestLog(), isEmpty);

        await tapText(tester, find.text("Reject"));
        await tester.enterText(find.byType(EditableText).last, "Too loud");
        await tapText(tester, find.text("Reject").last);
        expect(requestLog(), contains("POST /extensions/1/reject"));
        expect(
          fake.requests.firstWhere((r) => r.route.endsWith("/reject")).body,
          {"reason": "Too loud"},
        );
        expect(fake.extensions[0]["rejectionReason"], "Too loud");
      });
    });

    testWidgets("revoke and delete ask first", (tester) async {
      await tester.runAsync(() async {
        await openPage(tester);
        await tapText(tester, find.text("Approved"));
        fake.requests.clear();

        await tapText(tester, find.text("Revoke"));
        expect(find.text("Revoke Calm Pack?"), findsOneWidget);
        await tapText(tester, find.text("Cancel"));
        expect(requestLog(), isEmpty);
        await tapText(tester, find.text("Revoke"));
        await tapText(tester, find.text("Revoke").last);
        expect(requestLog(), contains("POST /extensions/2/revoke"));

        await tapText(tester, find.text("All"));
        fake.requests.clear();
        await tapText(tester, find.text("Delete").first);
        expect(find.text("Delete Neon Pack?"), findsOneWidget);
        expect(requestLog(), isNot(contains("DELETE /extensions/1")));
        await tapText(tester, find.text("Delete extension"));
        expect(requestLog(), contains("DELETE /extensions/1"));
        expect(fake.extensions.any((e) => e["id"] == 1), isFalse);
      });
    });

    testWidgets("download saves the zip under its name", (tester) async {
      await tester.runAsync(() async {
        await openPage(tester);
        await tapText(tester, find.text("Download"));
        expect(requestLog(), contains("GET /extensions/1/download"));
        expect(saved, "neon-pack-1.0.0.zip");
      });
    });
  });

  group("AdminAuditPageView", () {
    testWidgets("lists newest first and pages", (tester) async {
      await tester.runAsync(() async {
        for (var i = 1; i <= 3; i++) {
          fake.addAudit(
            action: "user.roles",
            target: "user:$i",
            detail: {
              "roles": ["admin"],
            },
          );
        }
        fake.addAudit(action: "session.close");
        await api.openSession(fake.password);
        useTallWindow(tester);
        await pumpPage(tester, AdminAuditPageView(api: api, pageSize: 3));
        await settle(tester);
        expect(find.text("Locked the admin session"), findsOneWidget);
        expect(find.text("1–3 of 4"), findsOneWidget);
        expect(find.textContaining("roles: admin"), findsNWidgets(2));
        await tapText(tester, find.text("Next"));
        expect(find.text("4–4 of 4"), findsOneWidget);
      });
    });
  });
}

String? saved;
