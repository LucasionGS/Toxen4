import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../sidepanel/sidepanel_section.dart";

/// Tells a settings tab it is shown as the page [title] of the phone layout,
/// so a tab whose own heading says the same leaves it out.
class MobileSettingsPageScope extends InheritedWidget {
  /// Provides [title] to [child].
  const MobileSettingsPageScope({
    super.key,
    required this.title,
    required super.child,
  });

  /// Title of the page the tab is in.
  final String title;

  /// Title of the settings page around [context]; null outside one.
  static String? titleOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<MobileSettingsPageScope>()
      ?.title;

  @override
  bool updateShouldNotify(MobileSettingsPageScope oldWidget) =>
      title != oldWidget.title;
}

/// One settings category as a phone page: a title bar with a back arrow
/// over the tab's [child], which scrolls under it.
///
/// The page owns its scroll controller, so the category list keeps the
/// panel's offset memory.
class MobileSettingsPage extends StatefulWidget {
  /// Creates a page titled [title] around [child].
  const MobileSettingsPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.child,
  });

  /// Height of the title bar and its back button, a phone touch target.
  static const barHeight = 56.0;

  /// Title in the bar.
  final String title;

  /// Called by the back arrow.
  final VoidCallback onBack;

  /// The tab's content.
  final Widget child;

  @override
  State<MobileSettingsPage> createState() => _MobileSettingsPageState();
}

class _MobileSettingsPageState extends State<MobileSettingsPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final padding = SidepanelSection.paddingOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.borderPrimary)),
          ),
          child: SizedBox(
            height: MobileSettingsPage.barHeight,
            child: Row(
              children: [
                ToxenInteractive(
                  onTap: widget.onBack,
                  canRequestFocus: false,
                  semanticsLabel: "Back to settings",
                  builder: (context, state) => SizedBox(
                    width: MobileSettingsPage.barHeight,
                    height: MobileSettingsPage.barHeight,
                    child: Center(
                      child: ToxenIcon(
                        "arrow-left",
                        size: 22,
                        color: state.pressed
                            ? colors.accentColor
                            : colors.textPrimary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.toxenText.h2,
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: padding,
            child: MobileSettingsPageScope(
              title: widget.title,
              child: widget.child,
            ),
          ),
        ),
      ],
    );
  }
}
