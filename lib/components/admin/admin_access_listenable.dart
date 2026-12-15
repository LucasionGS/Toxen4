import "package:flutter/foundation.dart";

import "../../toxen/server/account.dart";

/// Whether the signed-in account has the admin role, as a [ValueListenable]
/// for the admin sidepanel section's `visibleWhen`.
///
/// Cosmetic only: it hides the section from everyone else, while the server
/// checks the role and the admin session on every call.
final class AdminAccessListenable extends ChangeNotifier
    implements ValueListenable<bool> {
  AdminAccessListenable._() {
    Account.listenable.addListener(_onAccountChanged);
  }

  /// The one instance.
  static final instance = AdminAccessListenable._();

  var _value = Account.user?.isAdmin ?? false;

  @override
  bool get value => _value;

  void _onAccountChanged() {
    final next = Account.user?.isAdmin ?? false;
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }
}
