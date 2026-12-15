import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_tabs.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/settings.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "admin_audit_page.dart";
import "admin_controller.dart";
import "admin_dashboard.dart";
import "admin_extensions_page.dart";
import "admin_unlock_form.dart";
import "admin_users_page.dart";

/// The Admin section: the server's admin tools behind a password step-up.
///
/// Locked it shows [AdminUnlockForm]; unlocked it shows the Dashboard, Users,
/// Extensions and Audit pages. Shown only to accounts with the admin role
/// (`AdminAccessListenable`), which is cosmetic: the server checks the role
/// and the session on every call.
///
/// Reads the routes from `ToxenScope.of(context).server.admin`.
class AdminSection extends StatefulWidget {
  /// The page a section made from the scope starts on. The parity screens set
  /// it to capture each page; the app leaves it at the dashboard.
  static AdminPage startPage = AdminPage.dashboard;

  /// Creates the section. [controller] replaces the one it would make from
  /// the scope (tests and the parity screens); the caller disposes it then.
  const AdminSection({super.key, this.controller});

  /// The state to show, `null` = made from the scope.
  final AdminController? controller;

  @override
  State<AdminSection> createState() => _AdminSectionState();
}

class _AdminSectionState extends State<AdminSection> {
  AdminController? _own;

  AdminController get _controller => widget.controller ?? _own!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.controller != null || _own != null) return;
    _own = AdminController(
      api: ToxenScope.of(context).server.admin,
      initialPage: AdminSection.startPage,
    );
  }

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate =
        Settings.isLoaded && !Settings.get(SettingKeys.lowPerformanceMode);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return CustomScrollView(
          slivers: [
            SliverSectionHeader(title: "Admin", animate: animate),
            SliverPadding(
              padding: SidepanelSection.paddingOf(context),
              sliver: SliverToBoxAdapter(
                child: _controller.isUnlocked
                    ? _Unlocked(controller: _controller)
                    : AdminUnlockForm(controller: _controller),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Unlocked extends StatelessWidget {
  const _Unlocked({required this.controller});

  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final api = controller.api;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                "Admin tools are unlocked.",
                style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
              ),
            ),
            ToxenButton(
              label: "Lock",
              icon: "lock",
              variant: ToxenButtonVariant.outline,
              compact: true,
              onPressed: () => unawaited(controller.lock()),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ToxenTabs(
          wrap: true,
          dense: true,
          bottomGap: 16,
          selectedIndex: controller.page.index,
          onChanged: (index) => controller.selectPage(AdminPage.values[index]),
          tabs: [
            for (final page in AdminPage.values)
              ToxenTab(label: page.label, icon: page.icon),
          ],
        ),
        // Keyed by page, so each page loads fresh when it is opened
        KeyedSubtree(
          key: ValueKey(controller.page),
          child: switch (controller.page) {
            AdminPage.dashboard => AdminDashboard(api: api),
            AdminPage.users => AdminUsersPage(api: api),
            AdminPage.extensions => AdminExtensionsPage(api: api),
            AdminPage.audit => AdminAuditPageView(api: api),
          },
        ),
      ],
    );
  }
}
