import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../sidepanel/sidepanel_section.dart";
import "settings_tabs.dart";

/// The phone Settings front page: a heading over one row per category in
/// [tabs] (icon, title, one-line summary). A tap reports the tab to
/// [onOpen].
///
/// Scrolls with the panel's scroll controller, so the offset is remembered.
class MobileSettingsRoot extends StatelessWidget {
  /// Creates the list of [tabs].
  const MobileSettingsRoot({
    super.key,
    required this.tabs,
    required this.onOpen,
  });

  /// Row height, over the 48 dp touch target.
  static const rowHeight = 64.0;

  /// The categories, top to bottom.
  final List<SettingsTab> tabs;

  /// Called with the tab the user chose.
  final ValueChanged<SettingsTab> onOpen;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: SidepanelSection.paddingOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Settings", style: context.toxenText.h1),
          const SizedBox(height: 16),
          for (final tab in tabs) ...[
            _Row(tab: tab, onTap: () => onOpen(tab)),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.tab, required this.onTap});

  final SettingsTab tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: tab.title,
      builder: (context, state) => Container(
        constraints: const BoxConstraints(
          minHeight: MobileSettingsRoot.rowHeight,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: state.pressed ? colors.surfaceBgActive : colors.surfaceBg,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
        ),
        child: Row(
          children: [
            ToxenIcon(tab.pageIcon, size: 22, color: colors.accentColor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tab.title, style: text.copyWith(fontSize: 16)),
                  if (tab.summary.isNotEmpty)
                    Text(
                      tab.summary,
                      style: text.copyWith(
                        fontSize: 12.5,
                        color: colors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ToxenIcon("chevron-right", size: 20, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}
