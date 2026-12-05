import "../toxen_exception.dart";

ServerException _shape(String what) => ServerException(
  "The Toxen server sent a $what that isn't what Toxen expects. "
  "The server may be newer than this app.",
);

List<Friendship> _friendships(Object? value) {
  if (value is! List) return const [];
  return [
    for (final entry in value)
      if (entry is Map<String, Object?>) Friendship.fromJson(entry),
  ];
}

/// Another account as the friends API shows it.
final class FriendUser {
  /// Creates a friend user.
  const FriendUser({required this.id, required this.name, required this.email});

  /// Parses `{id, name, email}`.
  factory FriendUser.fromJson(Map<String, Object?> json) {
    final id = json["id"];
    if (id is! num) throw _shape("friend");
    return FriendUser(
      id: id.toInt(),
      name: json["name"] is String ? json["name"]! as String : "",
      email: json["email"] is String ? json["email"]! as String : "",
    );
  }

  /// Account id.
  final int id;

  /// Display name.
  final String name;

  /// Email.
  final String email;
}

/// State of a [Friendship].
enum FriendshipStatus {
  /// Sent, not answered yet.
  pending("pending"),

  /// Both are friends.
  accepted("accepted"),

  /// Refused.
  declined("declined");

  const FriendshipStatus(this.json);

  /// The value on the wire.
  final String json;
}

/// A friend request or friendship (`FRN-02`, `FRN-03`).
final class Friendship {
  /// Creates a friendship.
  const Friendship({
    required this.id,
    required this.status,
    required this.requester,
    required this.addressee,
    required this.createdAt,
  });

  /// Parses the server's friendship object (`createdAt` ISO).
  factory Friendship.fromJson(Map<String, Object?> json) {
    final id = json["id"];
    final requester = json["requester"];
    final addressee = json["addressee"];
    if (id is! num ||
        requester is! Map<String, Object?> ||
        addressee is! Map<String, Object?>) {
      throw _shape("friendship");
    }
    final created = json["createdAt"];
    return Friendship(
      id: id.toInt(),
      status: FriendshipStatus.values.firstWhere(
        (status) => status.json == json["status"],
        orElse: () => FriendshipStatus.pending,
      ),
      requester: FriendUser.fromJson(requester),
      addressee: FriendUser.fromJson(addressee),
      createdAt:
          (created is String ? DateTime.tryParse(created) : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  /// Friendship id, used to accept or decline.
  final int id;

  /// Where it stands.
  final FriendshipStatus status;

  /// Who sent the request.
  final FriendUser requester;

  /// Who received it.
  final FriendUser addressee;

  /// When it was sent.
  final DateTime createdAt;

  /// The other person, seen from the account with [myId].
  FriendUser other(int myId) => requester.id == myId ? addressee : requester;
}

/// `GET /friends`: accepted friendships and open requests.
final class FriendsList {
  /// Creates a list.
  const FriendsList({required this.friends, required this.pending});

  /// Parses `{friends, pending}`.
  factory FriendsList.fromJson(Map<String, Object?> json) {
    return FriendsList(
      friends: _friendships(json["friends"]),
      pending: _friendships(json["pending"]),
    );
  }

  /// Accepted friendships.
  final List<Friendship> friends;

  /// Requests waiting for an answer, sent and received.
  final List<Friendship> pending;
}

/// What a friend is listening to (`FRN-05`, `FRN-06`). Also what this
/// device sends as `now_playing`. Every field is optional on the wire.
final class NowPlaying {
  /// Creates a now-playing entry.
  const NowPlaying({
    this.title,
    this.artist,
    this.album,
    this.uid,
    this.duration,
  });

  /// Parses `{title, artist, album, uid, duration}`.
  factory NowPlaying.fromJson(Map<String, Object?> json) {
    String? text(String key) =>
        json[key] is String ? json[key]! as String : null;
    final duration = json["duration"];
    return NowPlaying(
      title: text("title"),
      artist: text("artist"),
      album: text("album"),
      uid: text("uid"),
      duration: duration is num ? duration : null,
    );
  }

  /// Song title.
  final String? title;

  /// Artist.
  final String? artist;

  /// Album.
  final String? album;

  /// Song uid.
  final String? uid;

  /// Length, as Toxen3 sends it (`MusicPlayerController.tsx:582`).
  final num? duration;

  /// The `now_playing` payload, nulls left out.
  Map<String, Object?> toJson() {
    return {
      if (title != null) "title": title,
      if (artist != null) "artist": artist,
      if (album != null) "album": album,
      if (uid != null) "uid": uid,
      if (duration != null) "duration": duration,
    };
  }
}

/// A friend's online state (`friends_presence`, `friend_presence`).
final class FriendPresence {
  /// Creates a presence.
  const FriendPresence({
    required this.userId,
    required this.online,
    this.nowPlaying,
  });

  /// Parses `{userId, status: "online"|"offline", nowPlaying?}`.
  factory FriendPresence.fromJson(Map<String, Object?> json) {
    final userId = json["userId"];
    if (userId is! num) throw _shape("presence");
    final nowPlaying = json["nowPlaying"];
    return FriendPresence(
      userId: userId.toInt(),
      online: json["status"] == "online",
      nowPlaying: nowPlaying is Map<String, Object?>
          ? NowPlaying.fromJson(nowPlaying)
          : null,
    );
  }

  /// The friend's account id.
  final int userId;

  /// Whether the friend is online.
  final bool online;

  /// What they play, or `null`.
  final NowPlaying? nowPlaying;
}
