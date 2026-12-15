import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/admin_types.dart";

/// Asks for the reason to reject [extension] and completes with it (`""` for
/// none), or `null` when the admin cancels. The reason is shown to the
/// author.
Future<String?> showAdminRejectDialog(
  BuildContext context,
  AdminStoreExtension extension,
) {
  final reason = TextEditingController();
  return showToxenModal<String>(
    context,
    title: "Reject ${extension.name}?",
    size: ToxenModalSize.sm,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "${extension.authorName} will see this reason. The extension "
          "stays out of the store.",
          style: TextStyle(
            color: context.toxenColors.textSecondary,
            fontSize: 15,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        ToxenTextInput(
          controller: reason,
          label: "Reason (optional)",
          minLines: 2,
          maxLines: 4,
          autofocus: true,
        ),
      ],
    ),
    footerBuilder: (context) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Cancel",
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        ToxenButton(
          label: "Reject",
          variant: ToxenButtonVariant.danger,
          onPressed: () => Navigator.of(context).pop(reason.text.trim()),
        ),
      ],
    ),
  ).whenComplete(reason.dispose);
}
