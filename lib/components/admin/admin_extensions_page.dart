import "dart:async";
import "dart:typed_data";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_segmented.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/admin_api.dart";
import "../../toxen/server/admin_types.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "admin_format.dart";
import "admin_reject_dialog.dart";
import "admin_widgets.dart";

/// Saves the downloaded zip of an extension, returns whether it was saved.
typedef AdminSaveFile = Future<bool> Function(String fileName, Uint8List bytes);

/// The Extensions page: moderation of the store submissions by status, with
/// download, approve, reject (with a reason), revoke and delete.
class AdminExtensionsPage extends StatefulWidget {
  /// Creates the page. [saveFile] replaces the platform's save dialog (tests).
  const AdminExtensionsPage({
    super.key,
    required this.api,
    this.saveFile,
    this.searchDelay = const Duration(milliseconds: 350),
  });

  /// The admin routes.
  final AdminApi api;

  /// What saves a downloaded zip; `null` = the save dialog of the platform.
  final AdminSaveFile? saveFile;

  /// The pause after typing before the search is sent.
  final Duration searchDelay;

  @override
  State<AdminExtensionsPage> createState() => _AdminExtensionsPageState();
}

class _AdminExtensionsPageState extends State<AdminExtensionsPage> {
  static const _statuses = ["pending", "approved", "rejected", "all"];

  final _search = TextEditingController();
  Timer? _debounce;
  List<AdminStoreExtension>? _extensions;
  String? _error;
  var _status = _statuses.first;
  var _isLoading = true;
  var _request = 0;
  // Id of the extension an action is running on
  int? _busyId;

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
      final list = await widget.api.extensions(
        status: _status,
        search: _search.text,
      );
      if (!mounted || request != _request) return;
      setState(() => _extensions = list);
    } on ToxenException catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && request == _request) setState(() => _isLoading = false);
    }
  }

  void _setStatus(String status) {
    if (status == _status) return;
    _status = status;
    unawaited(_load());
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(widget.searchDelay, () => unawaited(_load()));
  }

  /// Runs [action] on [extension] and reloads the list. [success] is the
  /// toast. Failures are error toasts.
  Future<void> _act(
    AdminStoreExtension extension,
    Future<Object?> Function() action,
    String success,
  ) async {
    if (_busyId != null) return;
    setState(() => _busyId = extension.id);
    try {
      await action();
      Notify.log(success, expiresIn: const Duration(seconds: 3));
      if (mounted) await _load();
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reject(AdminStoreExtension extension) async {
    final reason = await showAdminRejectDialog(context, extension);
    if (reason == null || !mounted) return;
    await _act(
      extension,
      () => widget.api.rejectExtension(extension.id, reason: reason),
      "Rejected ${extension.name}.",
    );
  }

  Future<void> _revoke(AdminStoreExtension extension) async {
    final confirmed = await confirmToxen(
      context,
      title: "Revoke ${extension.name}?",
      message:
          "It leaves the store. People who installed it keep it, but "
          "nobody can download it until it is approved again.",
      confirmLabel: "Revoke",
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _act(
      extension,
      () => widget.api.revokeExtension(extension.id),
      "Revoked ${extension.name}.",
    );
  }

  Future<void> _delete(AdminStoreExtension extension) async {
    final confirmed = await confirmToxen(
      context,
      title: "Delete ${extension.name}?",
      message:
          "This deletes version ${extension.version} and its file for good. "
          "It can't be undone.",
      confirmLabel: "Delete extension",
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _act(
      extension,
      () => widget.api.deleteExtension(extension.id),
      "Deleted ${extension.name}.",
    );
  }

  Future<void> _download(AdminStoreExtension extension) async {
    if (_busyId != null) return;
    setState(() => _busyId = extension.id);
    try {
      final bytes = await widget.api.downloadExtension(extension.id);
      if (!mounted) return;
      final fileName = "${extension.extensionId}-${extension.version}.zip";
      final saveFile = widget.saveFile ?? _savePlatform;
      if (await saveFile(fileName, bytes)) Notify.log("Saved $fileName.");
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<bool> _savePlatform(String fileName, Uint8List bytes) {
    return ToxenScope.of(context).platform.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: "application/zip",
      title: "Save extension",
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _extensions;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToxenSegmented<String>(
          expand: true,
          value: _status,
          onChanged: _setStatus,
          segments: [
            for (final status in _statuses)
              ToxenSegment(
                value: status,
                label: status[0].toUpperCase() + status.substring(1),
              ),
          ],
        ),
        const SizedBox(height: 12),
        ToxenTextInput(
          controller: _search,
          hint: "Search extensions",
          leadingIcon: "search",
          onChanged: _onSearchChanged,
        ),
        const SizedBox(height: 12),
        if (error != null)
          AdminErrorBox(message: error, onRetry: () => unawaited(_load()))
        else if (list == null)
          const AdminLoading()
        else if (list.isEmpty && !_isLoading)
          ToxenEmptyState(
            icon: "puzzle",
            title: _status == "all"
                ? "No extensions."
                : "No $_status extensions.",
          )
        else
          for (final extension in list) ...[
            _ExtensionCard(
              extension: extension,
              isBusy: _busyId != null,
              onApprove: () => unawaited(
                _act(
                  extension,
                  () => widget.api.approveExtension(extension.id),
                  "Approved ${extension.name}.",
                ),
              ),
              onReject: () => unawaited(_reject(extension)),
              onRevoke: () => unawaited(_revoke(extension)),
              onDelete: () => unawaited(_delete(extension)),
              onDownload: () => unawaited(_download(extension)),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _ExtensionCard extends StatelessWidget {
  const _ExtensionCard({
    required this.extension,
    required this.isBusy,
    required this.onApprove,
    required this.onReject,
    required this.onRevoke,
    required this.onDelete,
    required this.onDownload,
  });

  final AdminStoreExtension extension;
  final bool isBusy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onRevoke;
  final VoidCallback onDelete;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final status = extension.status;
    final reason = extension.rejectionReason;
    final statusColor = switch (status) {
      AdminExtensionStatus.pending => colors.warningColor,
      AdminExtensionStatus.approved => colors.successColor,
      AdminExtensionStatus.rejected => colors.errorColor,
    };
    VoidCallback? enabled(VoidCallback callback) => isBusy ? null : callback;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  "${extension.name} ${extension.version}",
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
              ToxenBadge(status.json, color: statusColor),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            "${extension.authorName}  ·  ${extension.downloads} downloads  ·  "
            "${formatAdminDate(extension.createdAt)}",
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
          if (extension.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              extension.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
            ),
          ],
          if (reason != null && reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              "Rejected: $reason",
              style: TextStyle(color: colors.errorColor, fontSize: 13),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status != AdminExtensionStatus.approved)
                ToxenButton(
                  label: "Approve",
                  icon: "check",
                  variant: ToxenButtonVariant.filled,
                  compact: true,
                  onPressed: enabled(onApprove),
                ),
              if (status == AdminExtensionStatus.pending)
                ToxenButton(
                  label: "Reject",
                  icon: "x",
                  variant: ToxenButtonVariant.danger,
                  compact: true,
                  onPressed: enabled(onReject),
                ),
              if (status == AdminExtensionStatus.approved)
                ToxenButton(
                  label: "Revoke",
                  icon: "ban",
                  variant: ToxenButtonVariant.danger,
                  compact: true,
                  onPressed: enabled(onRevoke),
                ),
              ToxenButton(
                label: "Download",
                icon: "download",
                variant: ToxenButtonVariant.outline,
                compact: true,
                onPressed: enabled(onDownload),
              ),
              ToxenButton(
                label: "Delete",
                icon: "trash",
                variant: ToxenButtonVariant.danger,
                compact: true,
                onPressed: enabled(onDelete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
