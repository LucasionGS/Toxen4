import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../helpers/markdown_lite.dart";
import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../toxen/settings.dart";
import "../../toxen/toxen_exception.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "change_notes.dart";

/// The Changes section: the change notes rendered from markdown (Toxen3
/// `ToxenApp.tsx getChangeLogs`; `NAV-18`). Reads the online copy, and the
/// copy bundled with the app when that fails. The reload button is shown
/// with advanced settings.
///
/// Reads services with `ToxenScope.of(context)`.
class ChangesPanel extends StatefulWidget {
  /// Creates the widget.
  const ChangesPanel({super.key});

  @override
  State<ChangesPanel> createState() => _ChangesPanelState();
}

class _ChangesPanelState extends State<ChangesPanel> {
  Future<ChangeNotesText>? _notes;

  void _reload() {
    ChangeNotes.reset();
    setState(() => _notes = null);
  }

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    final notes = _notes ??= ChangeNotes.load(platform);
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, _) {
        return CustomScrollView(
          slivers: [
            SliverSectionHeader(
              title: "Change logs",
              animate: !Settings.get(SettingKeys.lowPerformanceMode),
              actions: Settings.get(SettingKeys.showAdvancedSettings)
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: ToxenButton(
                        icon: "refresh",
                        label: "Reload change logs",
                        txStyle: ToxenTxStyle.action,
                        onPressed: _reload,
                      ),
                    )
                  : null,
            ),
            SliverPadding(
              padding: SidepanelSection.paddingOf(context),
              sliver: SliverToBoxAdapter(
                child: FutureBuilder<ChangeNotesText>(
                  future: notes,
                  builder: (context, snapshot) => _body(snapshot),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _body(AsyncSnapshot<ChangeNotesText> snapshot) {
    final error = snapshot.error;
    if (error != null) {
      return ToxenAlert(
        kind: ToxenAlertKind.error,
        title: "The change logs couldn't be loaded",
        message: error is ToxenException ? error.message : "$error",
      );
    }
    final notes = snapshot.data;
    if (notes == null) {
      return const Align(
        alignment: Alignment.centerLeft,
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notes.isBundled) ...[
          const ToxenAlert(
            kind: ToxenAlertKind.info,
            message:
                "Toxen couldn't reach the online change logs, so this is the "
                "copy that came with the app.",
          ),
          const SizedBox(height: 20),
        ],
        MarkdownLiteView.fromText(ChangeNotes.withoutTitle(notes.text)),
      ],
    );
  }
}
