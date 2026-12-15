import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/admin_api.dart";
import "../../toxen/server/admin_types.dart";
import "../../toxen/toxen_exception.dart";
import "../sync/sync_format.dart";
import "admin_user_dialog.dart";
import "admin_widgets.dart";

/// The Users page: a searchable, paged list of accounts. A tap opens
/// `showAdminUserDialog`.
class AdminUsersPage extends StatefulWidget {
  /// Creates the page.
  const AdminUsersPage({
    super.key,
    required this.api,
    this.pageSize = defaultPageSize,
    this.searchDelay = defaultSearchDelay,
    this.selfId,
  });

  /// Users per page.
  static const defaultPageSize = 50;

  /// How long typing in the search field pauses before it searches.
  static const defaultSearchDelay = Duration(milliseconds: 350);

  /// The admin routes.
  final AdminApi api;

  /// Users per page, at most 200.
  final int pageSize;

  /// The pause after typing before the search is sent.
  final Duration searchDelay;

  /// The signed-in admin's account id, `Account.user` by default.
  final int? selfId;

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  AdminUserPage? _page;
  String? _error;
  var _offset = 0;
  var _isLoading = true;
  // Tells a late answer that a newer request replaced it
  var _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await widget.api.users(
        search: _search.text,
        offset: _offset,
        limit: widget.pageSize,
      );
      if (!mounted || request != _request) return;
      setState(() => _page = page);
    } on ToxenException catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && request == _request) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(widget.searchDelay, () {
      _offset = 0;
      unawaited(_load());
    });
  }

  void _goTo(int offset) {
    _offset = offset < 0 ? 0 : offset;
    unawaited(_load());
  }

  void _replace(AdminUser updated) {
    final page = _page;
    if (page == null || !mounted) return;
    setState(() {
      _page = AdminUserPage(
        users: [
          for (final user in page.users) user.id == updated.id ? updated : user,
        ],
        total: page.total,
        offset: page.offset,
        limit: page.limit,
      );
    });
  }

  Future<void> _open(AdminUser user) => showAdminUserDialog(
    context,
    api: widget.api,
    user: user,
    selfId: widget.selfId ?? Account.user?.id,
    onChanged: _replace,
    onDeleted: () => unawaited(_load()),
  );

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToxenTextInput(
          controller: _search,
          hint: "Search by name or email",
          leadingIcon: "search",
          onChanged: _onSearchChanged,
        ),
        const SizedBox(height: 12),
        if (error != null)
          AdminErrorBox(message: error, onRetry: () => unawaited(_load()))
        else if (page == null)
          const AdminLoading()
        else ...[
          if (page.users.isEmpty)
            const ToxenEmptyState(
              icon: "users",
              title: "No users found.",
              message: "Try another name or email.",
            ),
          for (final user in page.users) ...[
            _UserRow(user: user, onTap: () => unawaited(_open(user))),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          AdminPager(
            offset: page.offset,
            count: page.users.length,
            total: page.total,
            onPrevious: _isLoading || !page.hasPrevious
                ? null
                : () => _goTo(page.offset - widget.pageSize),
            onNext: _isLoading || !page.hasNext
                ? null
                : () => _goTo(page.offset + widget.pageSize),
          ),
        ],
      ],
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.onTap});

  final AdminUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return AdminCard(
      onTap: onTap,
      semanticsLabel: "Manage ${user.username}",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  user.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (user.isAdmin) const ToxenBadge("Admin"),
              if (user.premium) ...[
                const SizedBox(width: 6),
                ToxenBadge("Premium", color: colors.successColor),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            user.email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
          ),
          const SizedBox(height: 2),
          Text(
            "#${user.id}  ·  ${user.trackCount} tracks  ·  "
            "${formatBytes(user.usedStorage)} of ${formatBytes(user.storageQuota)}",
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
