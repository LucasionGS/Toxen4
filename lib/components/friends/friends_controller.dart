import "dart:async";

import "package:flutter/foundation.dart";

import "../../toxen/server/friends.dart";
import "../../toxen/server/friends_api.dart";
import "../../toxen/server/server_socket.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// State of the Friends panel (Toxen3 `FriendsPanel` hooks): the friend list,
/// the pending requests and the live presences, with the actions on them.
///
/// Failures and confirmations go to [Notify], as in Toxen3. Create one while
/// the panel is mounted and [dispose] it with the panel: the socket events
/// are listened to only then.
class FriendsController extends ChangeNotifier {
  /// Creates the controller for the signed-in user [myId].
  FriendsController({
    required this.api,
    required this.socket,
    required this.myId,
  }) {
    for (final presence in socket.presences) {
      _presences[presence.userId] = presence;
    }
    _subscriptions.addAll([
      socket.presencesReplaced.listen(_replacePresences),
      socket.presenceChanged.listen((presence) => _setPresence(presence)),
      socket.friendRequest.listen(_onRequest),
      socket.friendAccepted.listen(_onAccepted),
    ]);
  }

  /// The friends routes.
  final FriendsApi api;

  /// The shared socket, for presence and live requests.
  final ServerSocket socket;

  /// The signed-in user's id, to tell which side of a friendship is the
  /// friend.
  final int myId;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _presences = <int, FriendPresence>{};
  var _friends = <Friendship>[];
  var _pending = <Friendship>[];
  var _isLoading = true;
  var _isAdding = false;
  var _isDisposed = false;

  /// The accepted friendships, online friends first.
  List<Friendship> get friends {
    final sorted = [..._friends];
    // Stable: friends keep their order within online and offline
    final online = [
      for (final friendship in sorted)
        if (isOnline(friendship)) friendship,
    ];
    final offline = [
      for (final friendship in sorted)
        if (!isOnline(friendship)) friendship,
    ];
    return [...online, ...offline];
  }

  /// The requests waiting for an answer.
  List<Friendship> get pending => List.unmodifiable(_pending);

  /// Whether the lists are being loaded.
  bool get isLoading => _isLoading;

  /// Whether a friend request is being sent.
  bool get isAdding => _isAdding;

  /// The other user of [friendship].
  FriendUser friendOf(Friendship friendship) => friendship.other(myId);

  /// The latest presence of [user], `null` before the socket reported it.
  FriendPresence? presenceOf(FriendUser user) => _presences[user.id];

  /// Whether the friend of [friendship] is online.
  bool isOnline(Friendship friendship) =>
      _presences[friendOf(friendship).id]?.online ?? false;

  //#region Actions

  /// Loads the friends and pending requests.
  Future<void> refresh() async {
    _isLoading = true;
    _notify();
    try {
      final list = await api.list();
      _friends = [...list.friends];
      _pending = [...list.pending];
    } on Object catch (error) {
      Notify.error(_reason(error, "Failed to load friends"));
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  /// Sends a friend request to [email]. Returns whether it was sent, so the
  /// panel can clear its field.
  Future<bool> add(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return false;
    _isAdding = true;
    _notify();
    try {
      final friendship = await api.sendRequest(trimmed);
      if (friendship.status == FriendshipStatus.accepted) {
        _addFriend(friendship);
        Notify.log("You are now friends!");
      } else {
        Notify.log("Friend request sent to ${friendship.addressee.name}");
      }
      return true;
    } on Object catch (error) {
      Notify.error(_reason(error, "Failed to send friend request"));
      return false;
    } finally {
      _isAdding = false;
      _notify();
    }
  }

  /// Accepts the pending [request].
  Future<void> accept(Friendship request) async {
    try {
      final accepted = await api.accept(request.id);
      _pending = [
        for (final item in _pending)
          if (item.id != request.id) item,
      ];
      _addFriend(accepted);
      Notify.log("You are now friends with ${accepted.requester.name}");
    } on Object catch (error) {
      Notify.error(_reason(error, "Failed to accept request"));
    }
    _notify();
  }

  /// Declines the pending [request].
  Future<void> decline(Friendship request) async {
    try {
      await api.decline(request.id);
      _pending = [
        for (final item in _pending)
          if (item.id != request.id) item,
      ];
    } on Object catch (error) {
      Notify.error(_reason(error, "Failed to decline request"));
    }
    _notify();
  }

  /// Removes the friend of [friendship].
  Future<void> remove(Friendship friendship) async {
    final friend = friendOf(friendship);
    try {
      await api.remove(friend.id);
      _friends = [
        for (final item in _friends)
          if (item.id != friendship.id) item,
      ];
      Notify.log("Removed ${friend.name} from friends");
    } on Object catch (error) {
      Notify.error(_reason(error, "Failed to remove friend"));
    }
    _notify();
  }

  //#endregion

  //#region Socket

  // `friends_presence` carries every friend's presence: friends missing
  // from it are offline, so the map is replaced, not merged
  void _replacePresences(List<FriendPresence> list) {
    _presences
      ..clear()
      ..addEntries([
        for (final presence in list) MapEntry(presence.userId, presence),
      ]);
    _notify();
  }

  void _setPresence(FriendPresence presence) {
    _presences[presence.userId] = presence;
    _notify();
  }

  void _onRequest(Friendship request) {
    if (_pending.any((item) => item.id == request.id)) return;
    _pending = [..._pending, request];
    Notify.log("Friend request from ${request.requester.name}");
    _notify();
  }

  void _onAccepted(Friendship friendship) {
    if (_friends.any((item) => item.id == friendship.id)) return;
    _friends = [..._friends, friendship];
    Notify.log("${friendship.addressee.name} accepted your friend request");
    _notify();
  }

  //#endregion

  void _addFriend(Friendship friendship) {
    if (_friends.any((item) => item.id == friendship.id)) return;
    _friends = [..._friends, friendship];
  }

  static String _reason(Object error, String fallback) =>
      error is ToxenException ? error.message : fallback;

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
