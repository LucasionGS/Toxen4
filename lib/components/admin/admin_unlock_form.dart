import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "admin_controller.dart";

/// The password step-up that opens an admin session. Shown while the admin
/// section is locked.
///
/// The password is only sent to the server's session route; the session that
/// comes back lives in memory and ends with the app, a logout, or 15 minutes
/// without use.
class AdminUnlockForm extends StatefulWidget {
  /// Creates the form for [controller].
  const AdminUnlockForm({super.key, required this.controller});

  /// Checks the password.
  final AdminController controller;

  @override
  State<AdminUnlockForm> createState() => _AdminUnlockFormState();
}

class _AdminUnlockFormState extends State<AdminUnlockForm> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    await widget.controller.unlock(_password.text);
    // The password is not kept once it was used
    if (mounted) _password.clear();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final error = controller.unlockError;
        final notice = controller.notice;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ToxenIcon("shield-lock", size: 22, color: colors.accentColor),
                const SizedBox(width: 10),
                Expanded(child: Text("Admin section locked", style: text.h2)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              "Enter your password to open the admin tools. The unlock lasts "
              "while you use it and ends after 15 minutes without use, or "
              "when you log out.",
              style: text.help,
            ),
            const SizedBox(height: 14),
            if (notice != null) ...[
              ToxenAlert(kind: ToxenAlertKind.warning, message: notice),
              const SizedBox(height: 12),
            ],
            if (error != null) ...[
              ToxenAlert(
                kind: ToxenAlertKind.error,
                title: "Couldn't unlock",
                message: error,
              ),
              const SizedBox(height: 12),
            ],
            ToxenTextInput(
              label: "Password",
              controller: _password,
              obscure: true,
              enabled: !controller.isUnlocking,
              onSubmitted: (_) => unawaited(_submit()),
            ),
            const SizedBox(height: 14),
            ToxenButton(
              label: controller.isUnlocking ? "Checking..." : "Unlock",
              icon: "lock-open",
              variant: ToxenButtonVariant.filled,
              onPressed: controller.isUnlocking
                  ? null
                  : () => unawaited(_submit()),
            ),
          ],
        );
      },
    );
  }
}
