import "package:material_ui/material_ui.dart";

import "../../toxen/interaction_mode.dart";
import "../shell/shell_controller.dart";
import "mobile_ui_controller.dart";

/// Android back for the mobile layout (B-16): closes the hero player, then
/// the More sheet, then the panel, and only then leaves the app.
///
/// Wraps [child] in a `PopScope` that blocks the pop while
/// [MobileUiController.hasBackTarget] and hands it to
/// [MobileUiController.handleBack]. Rebuilds on [ui] and [shell].
///
/// In the storyboard editor mode it blocks the pop and does nothing else:
/// the editor's own `PopScope` handles back, and Flutter calls every
/// `PopScope` of the route on one press, so acting here too would close
/// the (hidden) panel while the editor starts closing.
class MobileBackScope extends StatelessWidget {
  /// Creates the scope.
  const MobileBackScope({
    super.key,
    required this.ui,
    required this.shell,
    required this.child,
  });

  /// Holds the hero player and sheet state.
  final MobileUiController ui;

  /// Holds the panel state.
  final ShellController shell;

  /// The mobile layout.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ui, shell]),
      builder: (context, child) {
        final isEditing = shell.mode == InteractionMode.storyboardEditor;
        return PopScope(
          canPop: !isEditing && !ui.hasBackTarget,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && !isEditing) ui.handleBack();
          },
          child: child!,
        );
      },
      child: child,
    );
  }
}
