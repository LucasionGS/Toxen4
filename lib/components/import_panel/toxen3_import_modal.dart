import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../toxen/toxen3_import_gate.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "toxen3_import_panel.dart";

/// Height of the panel inside the modal; the modal scrolls when the window
/// is shorter.
const _panelHeight = 560.0;

/// Shows [Toxen3ImportPanel] in a kit modal and completes when it closes.
///
/// While the library is held for the import (`Toxen3ImportGate`), the modal
/// can only be closed with the panel's own button, and closing it ends the
/// hold: an applied import already dropped it, a skipped one is released
/// here, and the library is reloaded writable either way. Failures go to
/// [Notify].
Future<void> showToxen3ImportModal(BuildContext context) async {
  final services = ToxenScope.of(context);
  final isHeld = Toxen3ImportGate.isHeld;
  final controller = Toxen3ImportController();
  await showToxenModal<void>(
    context,
    title: "Import from Toxen3",
    size: ToxenModalSize.lg,
    dismissible: !isHeld,
    builder: (context) => SizedBox(
      height: _panelHeight,
      child: Toxen3ImportPanel(
        importer: services.importer,
        controller: controller,
      ),
    ),
    footerBuilder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ToxenButton(
            label: isHeld ? "Skip import" : "Close",
            variant: ToxenButtonVariant.outline,
            onPressed: () => Navigator.of(context).pop(),
          ),
          if (controller.canImport) ...[
            const SizedBox(width: 8),
            ToxenButton(
              label: "Import",
              variant: ToxenButtonVariant.filled,
              onPressed: controller.isBusy ? null : controller.apply,
            ),
          ],
        ],
      ),
    ),
  );
  controller.dispose();
  if (!isHeld) return;
  try {
    await Toxen3ImportGate.release(services.platform);
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}
