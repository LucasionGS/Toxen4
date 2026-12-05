import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/account/login_form.dart";
import "package:toxen/components/notifications/notify.dart";
import "package:toxen/toxen/result.dart";
import "package:toxen/toxen/server/user.dart";

User _user() => User.fromJson({
  "id": 7,
  "name": "Demo Listener",
  "email": "demo@example.invalid",
});

void main() {
  group("validateAuthForm", () {
    test("login needs an email and a password", () {
      expect(
        validateAuthForm(mode: AuthMode.login, email: "", password: "x"),
        "Enter your email and password.",
      );
      expect(
        validateAuthForm(mode: AuthMode.login, email: "a@b.c", password: ""),
        "Enter your email and password.",
      );
      expect(
        validateAuthForm(mode: AuthMode.login, email: "a@b.c", password: "x"),
        isNull,
      );
    });

    test("register needs a display name first", () {
      expect(
        validateAuthForm(
          mode: AuthMode.register,
          name: "  ",
          email: "a@b.c",
          password: "x",
          confirmPassword: "x",
        ),
        "Display name is required.",
      );
    });

    test("register needs matching passwords", () {
      expect(
        validateAuthForm(
          mode: AuthMode.register,
          name: "Mira",
          email: "a@b.c",
          password: "x",
          confirmPassword: "y",
        ),
        "Passwords do not match.",
      );
      expect(
        validateAuthForm(
          mode: AuthMode.register,
          name: "Mira",
          email: "a@b.c",
          password: "x",
          confirmPassword: "x",
        ),
        isNull,
      );
    });
  });

  group("LoginForm", () {
    Future<void> pumpForm(
      WidgetTester tester, {
      required Authenticate authenticate,
      VoidCallback? onSuccess,
    }) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LoginForm(
                authenticate: authenticate,
                onSuccess: onSuccess,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets("shows the error and doesn't send an empty form", (
      tester,
    ) async {
      var calls = 0;
      await pumpForm(
        tester,
        authenticate: (mode, name, email, password) async {
          calls++;
          return Success(_user());
        },
      );
      expect(find.text("Toxen login"), findsOneWidget);
      await tester.tap(find.text("Login"));
      await tester.pump();
      expect(find.text("Enter your email and password."), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets("switches to the registration form and back", (tester) async {
      await pumpForm(
        tester,
        authenticate: (mode, name, email, password) async => Success(_user()),
      );
      await tester.tap(find.text("Create one"));
      await tester.pump();
      expect(find.text("Create account"), findsNWidgets(2));
      expect(find.text("Display name"), findsOneWidget);
      expect(find.text("Confirm password"), findsOneWidget);
      await tester.tap(find.text("Log in"));
      await tester.pump();
      expect(find.text("Toxen login"), findsOneWidget);
      expect(find.text("Display name"), findsNothing);
    });

    testWidgets("sends the fields and reports a success", (tester) async {
      String? sentEmail;
      var succeeded = false;
      await pumpForm(
        tester,
        authenticate: (mode, name, email, password) async {
          sentEmail = email;
          return Success(_user());
        },
        onSuccess: () => succeeded = true,
      );
      await tester.enterText(
        find.byType(EditableText).at(0),
        " demo@example.invalid ",
      );
      await tester.enterText(find.byType(EditableText).at(1), "secret");
      await tester.tap(find.text("Login"));
      await tester.pump();
      await tester.pump();
      expect(sentEmail, "demo@example.invalid");
      expect(succeeded, isTrue);
      expect(find.text("Welcome, Demo Listener!"), findsNothing);
      expect(
        Notify.notifications.value.single.message,
        "Welcome, Demo Listener!",
      );
      // The welcome toast's timer must not outlive the test
      Notify.dismissAll();
    });

    testWidgets("shows what the server said when it refuses", (tester) async {
      await pumpForm(
        tester,
        authenticate: (mode, name, email, password) async =>
            const Failure("Wrong email or password."),
      );
      await tester.enterText(find.byType(EditableText).at(0), "a@b.c");
      await tester.enterText(find.byType(EditableText).at(1), "nope");
      await tester.tap(find.text("Login"));
      await tester.pump();
      await tester.pump();
      expect(find.text("Wrong email or password."), findsOneWidget);
      expect(find.text("Login"), findsOneWidget);
    });
  });
}
