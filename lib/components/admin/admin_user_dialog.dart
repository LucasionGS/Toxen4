import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/admin_api.dart";
import "../../toxen/server/admin_types.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../sync/sync_format.dart";
import "admin_format.dart";
import "admin_widgets.dart";

/// Opens the dialog that manages [user]: roles, quota, premium, password and
/// delete. [onChanged] gets each updated user, [onDeleted] runs after the
/// account was deleted. [selfId] is the signed-in admin's id: the dialog
/// won't remove their admin role or delete their account (the server refuses
/// both too).
///
/// The dialog closes by itself when the admin session ends.
Future<void> showAdminUserDialog(
  BuildContext context, {
  required AdminApi api,
  required AdminUser user,
  required ValueChanged<AdminUser> onChanged,
  required VoidCallback onDeleted,
  int? selfId,
}) {
  return showToxenModal<void>(
    context,
    title: user.username,
    size: ToxenModalSize.lg,
    builder: (dialogContext) => AdminUserDialogBody(
      api: api,
      user: user,
      selfId: selfId,
      onChanged: onChanged,
      onDeleted: () {
        onDeleted();
        Navigator.of(dialogContext).pop();
      },
    ),
    footerBuilder: (dialogContext) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Close",
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

/// The body of the user dialog.
class AdminUserDialogBody extends StatefulWidget {
  /// Creates the body for [user].
  const AdminUserDialogBody({
    super.key,
    required this.api,
    required this.user,
    required this.onChanged,
    required this.onDeleted,
    this.selfId,
  });

  /// The admin routes.
  final AdminApi api;

  /// The user to manage.
  final AdminUser user;

  /// The signed-in admin's id.
  final int? selfId;

  /// Called with each updated user.
  final ValueChanged<AdminUser> onChanged;

  /// Called after the account was deleted.
  final VoidCallback onDeleted;

  @override
  State<AdminUserDialogBody> createState() => _AdminUserDialogBodyState();
}

class _AdminUserDialogBodyState extends State<AdminUserDialogBody> {
  static const _tiers = ["basic", "pro", "ultimate"];

  final _quota = TextEditingController();
  final _days = TextEditingController(text: "30");
  final _password = TextEditingController();
  late AdminUser _user = widget.user;
  var _tier = _tiers.first;
  var _isBusy = false;

  bool get _isSelf => widget.selfId == _user.id;

  @override
  void initState() {
    super.initState();
    widget.api.session.addListener(_onSession);
  }

  @override
  void dispose() {
    widget.api.session.removeListener(_onSession);
    _quota.dispose();
    _days.dispose();
    _password.dispose();
    super.dispose();
  }

  // A locked section leaves no dialog open to act on a stale session
  void _onSession() {
    if (widget.api.session.value == null && mounted) {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  /// Runs [action] and keeps its answer. Failures are error toasts.
  Future<bool> _run(Future<AdminUser> Function() action, String success) async {
    if (_isBusy) return false;
    setState(() => _isBusy = true);
    try {
      final updated = await action();
      if (!mounted) return true;
      setState(() => _user = updated);
      widget.onChanged(updated);
      Notify.log(success, expiresIn: const Duration(seconds: 3));
      return true;
    } on ToxenException catch (error) {
      Notify.error(error.message);
      return false;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _setAdmin(bool isAdmin) {
    final roles = [
      for (final role in _user.roles)
        if (role != "admin") role,
      if (isAdmin) "admin",
    ];
    return _run(
      () => widget.api.setRoles(_user.id, roles),
      isAdmin
          ? "${_user.username} is an admin now."
          : "${_user.username} is not an admin any more.",
    );
  }

  Future<void> _applyQuota() {
    final quotaGb = int.tryParse(_quota.text.trim());
    if (quotaGb == null || quotaGb < 1) {
      Notify.error("Enter the quota in whole GB, at least 1.");
      return Future.value();
    }
    return _setQuota(quotaGb);
  }

  /// Sets the hand-set quota, or `null` to follow the plan.
  Future<void> _setQuota(int? quotaGb) async {
    final isSet = await _run(
      () => widget.api.setQuota(_user.id, quotaGb),
      quotaGb == null ? "The plan's quota applies again." : "Quota set.",
    );
    if (isSet) _quota.clear();
  }

  Future<void> _grant() {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > AdminApi.maxPremiumDays) {
      Notify.error(
        "Enter the days of premium (up to ${AdminApi.maxPremiumDays}), or 0 "
        "for lifetime.",
      );
      return Future.value();
    }
    return _run(
      () => widget.api.grantPremium(_user.id, days: days, tier: _tier),
      days == 0
          ? "Lifetime premium granted."
          : "Premium granted for $days days.",
    );
  }

  Future<void> _revoke() async {
    final confirmed = await confirmToxen(
      context,
      title: "Revoke premium?",
      message:
          "${_user.username} loses premium and the storage that comes "
          "with it right away.",
      confirmLabel: "Revoke premium",
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _run(() => widget.api.revokePremium(_user.id), "Premium revoked.");
  }

  Future<void> _resetPassword() async {
    final password = _password.text;
    if (password.length < 8) {
      Notify.error("The new password needs at least 8 characters.");
      return;
    }
    final confirmed = await confirmToxen(
      context,
      title: "Reset password?",
      message:
          "${_user.username} is signed out everywhere and has to use the "
          "new password to log in again.",
      confirmLabel: "Reset password",
      danger: true,
    );
    if (!confirmed || !mounted || _isBusy) return;
    setState(() => _isBusy = true);
    try {
      await widget.api.resetPassword(_user.id, password);
      // The server ended the admin's own session with their own password
      if (_isSelf) widget.api.lock();
      _password.clear();
      Notify.log(
        "Password reset for ${_user.username}.",
        expiresIn: const Duration(seconds: 3),
      );
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmToxen(
      context,
      title: "Delete ${_user.username}?",
      message:
          "This deletes the account of ${_user.email} and its "
          "${_user.trackCount} tracks. It can't be undone.",
      confirmLabel: "Delete account",
      danger: true,
    );
    if (!confirmed || !mounted || _isBusy) return;
    setState(() => _isBusy = true);
    try {
      await widget.api.deleteUser(_user.id);
      Notify.log(
        "Deleted ${_user.username}.",
        expiresIn: const Duration(seconds: 3),
      );
      widget.onDeleted();
    } on ToxenException catch (error) {
      Notify.error(error.message);
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final user = _user;
    final hasPremium = user.premium || user.subscription != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Summary(user: user),
        const AdminHeading("Roles"),
        ToxenCheckbox(
          label: "Admin",
          help: _isSelf
              ? "You can't remove your own admin role."
              : "Can use the admin section.",
          value: user.isAdmin,
          onChanged: _isBusy || (_isSelf && user.isAdmin)
              ? null
              : (value) => unawaited(_setAdmin(value)),
        ),
        const AdminHeading("Storage quota"),
        Text(
          user.storageQuotaOverride == null
              ? "Follows the plan: ${formatBytes(user.storageQuota)}."
              : "Set by hand: ${formatBytes(user.storageQuota)}.",
          style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            ToxenTextInput(
              controller: _quota,
              hint: "GB",
              width: 120,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              enabled: !_isBusy,
            ),
            ToxenButton(
              label: "Set quota",
              onPressed: _isBusy ? null : () => unawaited(_applyQuota()),
            ),
            if (user.storageQuotaOverride != null)
              ToxenButton(
                label: "Use plan quota",
                variant: ToxenButtonVariant.outline,
                onPressed: _isBusy ? null : () => unawaited(_setQuota(null)),
              ),
          ],
        ),
        const AdminHeading("Premium"),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            ToxenTextInput(
              controller: _days,
              label: "Days (0 = lifetime)",
              width: 170,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              enabled: !_isBusy,
            ),
            SizedBox(
              width: 150,
              child: ToxenSelect<String>(
                label: "Tier",
                options: [
                  for (final tier in _tiers)
                    ToxenSelectOption(
                      value: tier,
                      label: tier[0].toUpperCase() + tier.substring(1),
                    ),
                ],
                value: _tier,
                onChanged: _isBusy
                    ? null
                    : (tier) => setState(() => _tier = tier),
              ),
            ),
            ToxenButton(
              label: "Grant premium",
              icon: "crown",
              onPressed: _isBusy ? null : () => unawaited(_grant()),
            ),
            ToxenButton(
              label: "Revoke premium",
              variant: ToxenButtonVariant.danger,
              onPressed: _isBusy || !hasPremium
                  ? null
                  : () => unawaited(_revoke()),
            ),
          ],
        ),
        if (user.subscription?.hasPaddle ?? false)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              "A Paddle subscription is attached. Revoking premium here "
              "doesn't cancel it.",
              style: TextStyle(color: colors.textMuted, fontSize: 12.5),
            ),
          ),
        const AdminHeading("Password"),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            ToxenTextInput(
              controller: _password,
              label: "New password (8 or more characters)",
              obscure: true,
              width: 280,
              enabled: !_isBusy,
            ),
            ToxenButton(
              label: "Reset password",
              variant: ToxenButtonVariant.danger,
              onPressed: _isBusy ? null : () => unawaited(_resetPassword()),
            ),
          ],
        ),
        const AdminHeading("Delete"),
        Align(
          alignment: Alignment.centerLeft,
          child: ToxenButton(
            label: "Delete account",
            icon: "trash",
            variant: ToxenButtonVariant.danger,
            tooltip: _isSelf ? "You can't delete your own account." : null,
            onPressed: _isBusy || _isSelf ? null : () => unawaited(_delete()),
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final subscription = user.subscription;
    final style = TextStyle(color: colors.textSecondary, fontSize: 13.5);
    final expires = subscription?.expiresAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(user.email, style: style.copyWith(color: colors.textPrimary)),
        const SizedBox(height: 4),
        Text(
          "Account ${user.id}, created ${formatAdminDate(user.createdAt)}. "
          "${user.trackCount} tracks, ${formatQuotaUsage(user.usedStorage, user.storageQuota)}",
          style: style,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final role in user.roles) ToxenBadge(role),
            if (user.premium) ToxenBadge("Premium", color: colors.successColor),
          ],
        ),
        if (subscription != null) ...[
          const SizedBox(height: 8),
          Text(
            [
              if (subscription.tier != null) "Tier ${subscription.tier}",
              subscription.active ? "active" : "not active",
              if (expires != null)
                "until ${formatAdminDate(expires)}"
              else if (subscription.active)
                "no end date",
            ].join(", "),
            style: style,
          ),
        ],
      ],
    );
  }
}
