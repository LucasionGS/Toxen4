import "dart:async";

import "package:flutter/foundation.dart";

import "../../toxen/server/admin_api.dart";
import "../../toxen/server/admin_types.dart";
import "../../toxen/toxen_exception.dart";

/// The pages of the unlocked admin section.
enum AdminPage {
  /// The stats cards.
  dashboard("Dashboard", "chart-bar"),

  /// Search, roles, quota, premium, passwords and deletes.
  users("Users", "users"),

  /// Store moderation.
  extensions("Extensions", "puzzle"),

  /// The log of what admins did.
  audit("Audit", "list-details");

  const AdminPage(this.label, this.icon);

  /// Tab label.
  final String label;

  /// Tabler icon name.
  final String icon;
}

/// State of the admin section: locked or unlocked, the open page, and why it
/// locked.
///
/// The session itself is [AdminApi.session] (in memory only); this controller
/// follows it. It locks the section when the session runs out: at the expiry
/// the API slid to with every call, or when the server says it ended
/// (`admin_session_*`, a logout, a token change). Create one while the
/// section is mounted and [dispose] it with the section.
class AdminController extends ChangeNotifier {
  /// Creates the controller. [clock] is for tests.
  AdminController({
    required this.api,
    this.initialPage = AdminPage.dashboard,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _page = initialPage;
    _isUnlocked = api.isUnlocked;
    api.session.addListener(_onSession);
    _watchExpiry();
  }

  /// The admin routes.
  final AdminApi api;

  /// The page shown first, and again after each unlock.
  final AdminPage initialPage;

  final DateTime Function() _clock;
  var _isUnlocked = false;
  var _isUnlocking = false;
  var _isLocking = false;
  var _isDisposed = false;
  late AdminPage _page;
  String? _unlockError;
  String? _notice;
  String? _timeoutNotice;
  Timer? _expiry;

  /// Whether a session is open.
  bool get isUnlocked => _isUnlocked;

  /// Whether the password is being checked.
  bool get isUnlocking => _isUnlocking;

  /// The page shown while unlocked.
  AdminPage get page => _page;

  /// A sentence for the unlock form when the last try failed, `null` for
  /// none.
  String? get unlockError => _unlockError;

  /// Why the section locked on its own (expired, ended by the server), shown
  /// above the unlock form. `null` after a lock the admin asked for.
  String? get notice => _notice;

  /// Opens the page [page].
  void selectPage(AdminPage page) {
    if (_page == page) return;
    _page = page;
    notifyListeners();
  }

  /// Checks [password] and unlocks. A failure sets [unlockError]. Returns
  /// whether the section is unlocked.
  Future<bool> unlock(String password) async {
    if (_isUnlocking) return false;
    if (password.isEmpty) {
      _unlockError = "Enter your password.";
      notifyListeners();
      return false;
    }
    _isUnlocking = true;
    _unlockError = null;
    notifyListeners();
    try {
      await api.openSession(password);
      _notice = null;
      return true;
    } on ServerException catch (error) {
      _unlockError = adminUnlockMessage(error);
      return false;
    } on ToxenException catch (error) {
      _unlockError = error.message;
      return false;
    } finally {
      _isUnlocking = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  /// Ends the session on the server and locks the section.
  Future<void> lock() async {
    _isLocking = true;
    try {
      await api.closeSession();
    } finally {
      _isLocking = false;
    }
    // A failed DELETE keeps nothing: the API forgot the session already
    _notice = null;
    _timeoutNotice = null;
    _onSession();
  }

  void _onSession() {
    _watchExpiry();
    final unlocked = api.isUnlocked;
    if (unlocked == _isUnlocked) return;
    _isUnlocked = unlocked;
    if (unlocked) {
      _page = initialPage;
      _unlockError = null;
    } else if (!_isLocking) {
      _notice =
          _timeoutNotice ??
          "The admin session ended. Enter your password to continue.";
    }
    _timeoutNotice = null;
    if (!_isDisposed) notifyListeners();
  }

  // Locks at the session's expiry. Every call slides it, so the timer is set
  // again each time the session changes
  void _watchExpiry() {
    _expiry?.cancel();
    _expiry = null;
    final session = api.session.value;
    if (session == null) return;
    final wait = session.expiresAt.difference(_clock());
    if (wait <= Duration.zero) {
      _expire(session);
      return;
    }
    _expiry = Timer(wait, () => _expire(session));
  }

  void _expire(AdminSession session) {
    if (_isDisposed || api.session.value?.token != session.token) return;
    final minutes = session.idleTimeout.inMinutes;
    _timeoutNotice = minutes > 0
        ? "The admin session timed out after $minutes minutes without use. "
              "Enter your password to continue."
        : "The admin session timed out. Enter your password to continue.";
    api.lock();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _expiry?.cancel();
    api.session.removeListener(_onSession);
    super.dispose();
  }
}

/// The sentence the unlock form shows for a failed password step-up.
String adminUnlockMessage(ServerException error) {
  switch (error.adminCode) {
    case AdminErrorCode.invalidPassword:
      return "Wrong password. Try again.";
    case AdminErrorCode.adminRequired:
      return "This account doesn't have the admin role.";
    case AdminErrorCode.rateLimited:
      final wait = error.retryAfter;
      if (wait == null) return "Too many attempts. Try again later.";
      final minutes = (wait.inSeconds / 60).ceil().clamp(1, 1 << 20);
      return "Too many attempts. Try again in $minutes "
          "${minutes == 1 ? "minute" : "minutes"}.";
    default:
      // A server without the v3 admin API answers its plain 404, with no
      // `{code}`: the TypeScript stream server before the Dart one.
      if (error.status == 404 && error.adminCode == null) {
        return "This server doesn't have the admin tools yet. They need the "
            "new Toxen server.";
      }
      if (error.status == 0 || error.status == 502 || error.status == 503) {
        return "Could not reach the Toxen server. Check your connection and "
            "the server address in Settings.";
      }
      return error.message;
  }
}
