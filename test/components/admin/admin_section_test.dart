import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/admin/admin_controller.dart";
import "package:toxen/components/admin/admin_section.dart";
import "package:toxen/theme/kit/toxen_tabs.dart";
import "package:toxen/toxen/server/admin_api.dart";

import "../../fakes/fake_admin_server.dart";
import "admin_test_support.dart";
import "admin_widget_support.dart";

Finder _tab(String label) =>
    find.descendant(of: find.byType(ToxenTabs), matching: find.text(label));

void main() {
  late FakeAdminServer fake;
  late AdminApi api;
  late AdminController controller;

  setUp(() {
    final fixture = adminFixture();
    fake = fixture.$1;
    api = fixture.$2;
    fake.stats = {...fake.stats, "totalUsers": 321, "pendingExtensions": 4};
    controller = AdminController(api: api);
  });

  tearDown(() {
    controller.dispose();
    api.dispose();
  });

  Future<void> pumpSection(WidgetTester tester) {
    useTallWindow(tester);
    return pumpPage(
      tester,
      SizedBox(height: 1600, child: AdminSection(controller: controller)),
    );
  }

  testWidgets("locked shows the unlock form and no admin page", (tester) async {
    await tester.runAsync(() async {
      await pumpSection(tester);
      expect(find.text("Admin section locked"), findsOneWidget);
      expect(find.text("Unlock"), findsOneWidget);
      expect(find.text("Dashboard"), findsNothing);
      expect(fake.requests, isEmpty);
    });
  });

  testWidgets("a wrong password shows the message and stays locked", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await pumpSection(tester);
      await tester.enterText(find.byType(EditableText), "nope");
      await tapText(tester, find.text("Unlock"));
      expect(find.text("Wrong password. Try again."), findsOneWidget);
      expect(find.text("Admin section locked"), findsOneWidget);
      // The field was emptied
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
    });
  });

  testWidgets("an empty password is refused before any request", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await pumpSection(tester);
      await tapText(tester, find.text("Unlock"));
      expect(find.text("Enter your password."), findsOneWidget);
      expect(fake.requests, isEmpty);
    });
  });

  testWidgets("the right password opens the dashboard", (tester) async {
    await tester.runAsync(() async {
      await pumpSection(tester);
      await tester.enterText(find.byType(EditableText), fake.password);
      await tapText(tester, find.text("Unlock"));
      expect(find.text("Admin section locked"), findsNothing);
      expect(find.text("Dashboard"), findsOneWidget);
      expect(find.text("321"), findsOneWidget);
      expect(find.text("Lock"), findsOneWidget);
    });
  });

  testWidgets("the tabs switch pages", (tester) async {
    await tester.runAsync(() async {
      await api.openSession(fake.password);
      await pumpSection(tester);
      await settle(tester);
      await tapText(tester, _tab("Users"));
      expect(find.text("Mira"), findsOneWidget);
      await tapText(tester, _tab("Audit"));
      expect(find.text("Nothing in the log yet."), findsOneWidget);
      await tapText(tester, _tab("Extensions"));
      expect(find.text("No pending extensions."), findsOneWidget);
    });
  });

  testWidgets("Lock ends the session and shows the form", (tester) async {
    await tester.runAsync(() async {
      await api.openSession(fake.password);
      await pumpSection(tester);
      await settle(tester);
      await tapText(tester, find.text("Lock"));
      expect(find.text("Admin section locked"), findsOneWidget);
      expect(fake.requests.last.method, "DELETE");
      expect(api.isUnlocked, isFalse);
    });
  });

  testWidgets("auto-locks with a notice when the server ends the session", (
    tester,
  ) async {
    await tester.runAsync(() async {
      await api.openSession(fake.password);
      await pumpSection(tester);
      await settle(tester);
      expect(find.text("Dashboard"), findsOneWidget);

      fake.expireSession();
      await tapText(tester, _tab("Users"));
      expect(find.text("Admin section locked"), findsOneWidget);
      expect(
        find.text("The admin session ended. Enter your password to continue."),
        findsOneWidget,
      );
      expect(api.isUnlocked, isFalse);
    });
  });

  testWidgets("auto-locks when the session times out", (tester) async {
    await tester.runAsync(() async {
      fake.idleTimeoutSeconds = 1;
      await api.openSession(fake.password);
      await pumpSection(tester);
      await settle(tester);
      expect(find.text("Dashboard"), findsOneWidget);

      await Future<void>.delayed(const Duration(milliseconds: 1000));
      await tester.pump();
      expect(find.text("Admin section locked"), findsOneWidget);
      expect(find.textContaining("timed out"), findsOneWidget);
    });
  });

  testWidgets("locks when the account logs out", (tester) async {
    await tester.runAsync(() async {
      await api.openSession(fake.password);
      await pumpSection(tester);
      await settle(tester);
      api.lock();
      await tester.pump();
      expect(find.text("Admin section locked"), findsOneWidget);
    });
  });
}
