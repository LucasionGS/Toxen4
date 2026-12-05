import "package:flutter/foundation.dart";

import "../../toxen/server/account.dart";

/// Whether an account is signed in, as a [ValueListenable] for the sidepanel
/// sections that exist only then (Friends; Toxen3 `User.getCurrentUser() &&`).
final class SignedInListenable extends ChangeNotifier
    implements ValueListenable<bool> {
  SignedInListenable._() {
    Account.listenable.addListener(_onAccountChanged);
  }

  /// The one instance.
  static final instance = SignedInListenable._();

  var _value = Account.isLoggedIn;

  @override
  bool get value => _value;

  void _onAccountChanged() {
    final next = Account.isLoggedIn;
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }
}
