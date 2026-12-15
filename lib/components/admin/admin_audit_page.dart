import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/admin_api.dart";
import "../../toxen/server/admin_types.dart";
import "../../toxen/toxen_exception.dart";
import "admin_format.dart";
import "admin_widgets.dart";

/// The Audit page: what admins did, newest first, in pages.
class AdminAuditPageView extends StatefulWidget {
  /// Creates the page.
  const AdminAuditPageView({
    super.key,
    required this.api,
    this.pageSize = defaultPageSize,
  });

  /// Entries per page.
  static const defaultPageSize = 50;

  /// The admin routes.
  final AdminApi api;

  /// Entries per page, at most 200.
  final int pageSize;

  @override
  State<AdminAuditPageView> createState() => _AdminAuditPageViewState();
}

class _AdminAuditPageViewState extends State<AdminAuditPageView> {
  AdminAuditPage? _page;
  String? _error;
  var _offset = 0;
  var _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await widget.api.audit(
        offset: _offset,
        limit: widget.pageSize,
      );
      if (!mounted) return;
      setState(() => _page = page);
    } on ToxenException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goTo(int offset) {
    _offset = offset < 0 ? 0 : offset;
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final error = _error;
    if (error != null) {
      return AdminErrorBox(message: error, onRetry: () => unawaited(_load()));
    }
    if (page == null) return const AdminLoading();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (page.entries.isEmpty)
          const ToxenEmptyState(
            icon: "list-details",
            title: "Nothing in the log yet.",
          ),
        for (final entry in page.entries) ...[
          _EntryRow(entry: entry),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
        AdminPager(
          offset: _offset,
          count: page.entries.length,
          total: page.total,
          onPrevious: _isLoading || _offset == 0
              ? null
              : () => _goTo(_offset - widget.pageSize),
          onNext: _isLoading || _offset + page.entries.length >= page.total
              ? null
              : () => _goTo(_offset + widget.pageSize),
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final AdminAuditEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final target = describeAuditTarget(entry.target);
    final detail = describeAuditDetail(entry.detail);
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              describeAuditAction(entry.action),
              if (target.isNotEmpty) target,
            ].join(", "),
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            "${entry.actorName}  ·  ${formatAdminTime(entry.at)}",
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              detail,
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}
