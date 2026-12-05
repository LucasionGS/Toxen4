import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/result.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/user.dart";
import "../notifications/notify.dart";

/// Which of the two forms [LoginForm] shows.
enum AuthMode {
  /// Log in to an existing account.
  login,

  /// Create an account.
  register,
}

/// Checks the form before anything is sent (Toxen3 `LoginForm.tsx`
/// `handleSubmit`, `ACC-02`). Returns the sentence to show, or `null` when
/// the fields are fine.
String? validateAuthForm({
  required AuthMode mode,
  String name = "",
  required String email,
  required String password,
  String confirmPassword = "",
}) {
  if (mode == AuthMode.register && name.trim().isEmpty) {
    return "Display name is required.";
  }
  if (email.trim().isEmpty || password.isEmpty) {
    return "Enter your email and password.";
  }
  if (mode == AuthMode.register && password != confirmPassword) {
    return "Passwords do not match.";
  }
  return null;
}

/// Runs the login or the registration. The form passes its fields; tests
/// swap this for a fake.
typedef Authenticate = Future<Result<User>> Function(
  AuthMode mode,
  String name,
  String email,
  String password,
);

Future<Result<User>> _authenticateWithAccount(
  AuthMode mode,
  String name,
  String email,
  String password,
) => mode == AuthMode.register
    ? Account.register(name.trim(), email, password)
    : Account.login(email, password);

/// The login and registration form (`ACC-02`; Toxen3 `LoginForm.tsx`):
/// "Toxen login" with email and password, or "Create account" with a display
/// name and a confirmation, and a link that switches between them.
///
/// A success shows the welcome toast and calls [onSuccess]; the rest (sync,
/// socket, library) follows from `Account.events.changed`.
class LoginForm extends StatefulWidget {
  /// Creates the form.
  const LoginForm({
    super.key,
    this.onSuccess,
    this.authenticate = _authenticateWithAccount,
    this.initialMode = AuthMode.login,
    this.initialEmail = "",
  });

  /// Called after a successful login or registration.
  final VoidCallback? onSuccess;

  /// What submitting does, [Account] by default.
  final Authenticate authenticate;

  /// The form shown first.
  final AuthMode initialMode;

  /// The email the field starts with.
  final String initialEmail;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late AuthMode _mode = widget.initialMode;
  var _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _switchMode(AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_loading) return;
    final invalid = validateAuthForm(
      mode: _mode,
      name: _name.text,
      email: _email.text,
      password: _password.text,
      confirmPassword: _confirm.text,
    );
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    final mode = _mode;
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await widget.authenticate(
      mode,
      _name.text,
      _email.text.trim(),
      _password.text,
    );
    if (!mounted) return;
    switch (result) {
      case Success(:final data):
        setState(() => _loading = false);
        Notify.notify(
          title: mode == AuthMode.register
              ? "Registration successful"
              : "Log in successful",
          message: "Welcome, ${data.name}!",
          expiresIn: const Duration(milliseconds: 2500),
        );
        widget.onSuccess?.call();
      case Failure(:final message):
        setState(() {
          _loading = false;
          _error = message.isEmpty
              ? (mode == AuthMode.register
                    ? "Registration failed"
                    : "Login failed")
              : message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final colors = context.toxenColors;
    final isRegister = _mode == AuthMode.register;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(isRegister ? "Create account" : "Toxen login", style: text.h2),
        const SizedBox(height: 4),
        Text(
          isRegister
              ? "Create a new Toxen Stream account."
              : "Log in to your Toxen account to access your songs and "
                    "settings.",
          style: text.help,
        ),
        const SizedBox(height: 12),
        if (error != null) ...[
          ToxenAlert(
            kind: ToxenAlertKind.error,
            title: "Error",
            message: error,
          ),
          const SizedBox(height: 12),
        ],
        if (isRegister) ...[
          ToxenTextInput(
            label: "Display name",
            controller: _name,
            enabled: !_loading,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 10),
        ],
        ToxenTextInput(
          label: "Email",
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          enabled: !_loading,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 10),
        ToxenTextInput(
          label: "Password",
          controller: _password,
          obscure: true,
          enabled: !_loading,
          onSubmitted: (_) => _submit(),
        ),
        if (isRegister) ...[
          const SizedBox(height: 10),
          ToxenTextInput(
            label: "Confirm password",
            controller: _confirm,
            obscure: true,
            enabled: !_loading,
            onSubmitted: (_) => _submit(),
          ),
        ],
        const SizedBox(height: 14),
        ToxenButton(
          label: _loading
              ? (isRegister ? "Creating account..." : "Logging in...")
              : (isRegister ? "Create account" : "Login"),
          variant: ToxenButtonVariant.filled,
          onPressed: _loading ? null : _submit,
        ),
        const SizedBox(height: 10),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              isRegister
                  ? "Already have an account? "
                  : "Don't have an account? ",
              style: text.help,
            ),
            ToxenInteractive(
              onTap: () =>
                  _switchMode(isRegister ? AuthMode.login : AuthMode.register),
              builder: (context, state) => Text(
                isRegister ? "Log in" : "Create one",
                style: text.help.copyWith(
                  color: colors.accentColor,
                  decoration: state.isHot ? TextDecoration.underline : null,
                  decorationColor: colors.accentColor,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
