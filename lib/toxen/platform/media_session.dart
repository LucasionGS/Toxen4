/// The OS media session (`PB-18`, `MSE-01`, `MSE-02`, `KEY-17`): now-playing
/// metadata, the playback state shown in the notification, lock screen,
/// MPRIS or SMTC, the commands the OS sends back (media keys, headset
/// buttons, notification buttons), and audio focus on mobile.
///
/// `AudioServiceMediaSession` (`audio_service`, `audio_session`) on Android,
/// iOS, macOS, Linux (MPRIS) and Windows (SMTC); [NoMediaSession] on the web
/// until Phase 6 and in the tools. Exposed as `ToxenPlatform.mediaSession`.
/// Nothing talks to the OS until [start]; `MediaSessionBridge` mirrors the
/// player into it.
abstract interface class MediaSession {
  /// Whether this platform has a media session. When `false`, [start] and
  /// the updates do nothing.
  bool get isAvailable;

  /// How often the position must be re-sent while playing, or `null` when
  /// the OS extrapolates it from the last update (Android, iOS, SMTC). MPRIS
  /// clients poll a fixed position, so Linux asks for a refresh.
  Duration? get positionRefreshInterval;

  /// Commands from the OS: notification and lock-screen buttons, media keys,
  /// headset buttons, `playerctl`.
  Stream<MediaCommand> get commands;

  /// Audio focus changes on mobile: calls, other apps, headphones unplugged.
  /// Empty where the OS has no audio focus.
  Stream<AudioFocusEvent> get focusEvents;

  /// Registers the session with the OS. Called once, from `bootstrap.dart`.
  /// Throws a `ToxenException` when the OS service can't be started.
  Future<void> start();

  /// Shows [item] as now playing, or clears it with `null`.
  Future<void> setNowPlaying(NowPlaying? item);

  /// Shows [state] in the OS controls.
  Future<void> setPlayback(MediaPlaybackState state);

  /// Asks the OS for audio focus before or as playback starts. Returns
  /// `false` when the OS refused, such as during a phone call. Always `true`
  /// where there is no audio focus.
  Future<bool> requestFocus();

  /// Removes the session from the OS.
  Future<void> dispose();
}

/// What the OS shows as now playing.
final class NowPlaying {
  /// Creates now-playing metadata for the song with id [id].
  const NowPlaying({
    required this.id,
    required this.title,
    this.artist,
    this.album,
    this.duration,
    this.artwork,
  });

  /// The song's uid.
  final String id;

  /// The title, "Unknown Title" when the song has none.
  final String title;

  /// The artist as shown in Toxen, or `null`.
  final String? artist;

  /// The album, or `null`.
  final String? album;

  /// The length, or `null` while unknown.
  final Duration? duration;

  /// The image shown as artwork: a `file:` URI, a `toxen-song:` URI
  /// ([SongFileUri]) for songs without files on disk, or `null`.
  final Uri? artwork;

  @override
  bool operator ==(Object other) =>
      other is NowPlaying &&
      other.id == id &&
      other.title == title &&
      other.artist == artist &&
      other.album == album &&
      other.duration == duration &&
      other.artwork == artwork;

  @override
  int get hashCode => Object.hash(id, title, artist, album, duration, artwork);

  @override
  String toString() => "NowPlaying($id, $artist - $title, $duration)";
}

/// The playback state the OS shows, with the position at [updatedAt] so the
/// OS can extrapolate it.
final class MediaPlaybackState {
  /// Creates a playback state.
  const MediaPlaybackState({
    required this.hasSong,
    required this.isPlaying,
    required this.position,
    required this.updatedAt,
    this.speed = 1,
    this.shuffle = false,
    this.repeat = false,
    this.isStopped = false,
  });

  /// Whether a song is loaded. Without one the session shows as idle.
  final bool hasSong;

  /// Whether the song is playing (not paused or ended).
  final bool isPlaying;

  /// The position at [updatedAt].
  final Duration position;

  /// When [position] was read.
  final DateTime updatedAt;

  /// Playback speed, 1 = normal.
  final double speed;

  /// Whether Next picks a random song.
  final bool shuffle;

  /// Whether the current song repeats.
  final bool repeat;

  /// Whether the OS asked to stop and playback hasn't started since. The
  /// song stays loaded and paused, but the session may leave the OS (on
  /// Android the notification goes and the service leaves the foreground).
  final bool isStopped;

  @override
  String toString() =>
      "MediaPlaybackState(${isPlaying ? "playing" : "paused"}, $position, "
      "song: $hasSong, shuffle: $shuffle, repeat: $repeat, speed: $speed, "
      "stopped: $isStopped)";
}

/// What a [MediaCommand] asks for.
enum MediaAction {
  play,
  pause,
  toggle,
  next,
  previous,

  /// Pause, and leave the OS controls until playback starts again (see
  /// [MediaPlaybackState.isStopped]).
  stop,

  /// Move to [MediaCommand.position].
  seek,

  /// Turn shuffle on or off, per [MediaCommand.isEnabled].
  shuffle,

  /// Turn repeat on or off, per [MediaCommand.isEnabled].
  repeat,
}

/// A command from the OS media controls.
final class MediaCommand {
  /// Creates a command. [MediaAction.seek] needs [position];
  /// [MediaAction.shuffle] and [MediaAction.repeat] need [isEnabled].
  const MediaCommand(this.action, {this.position, this.isEnabled})
    : assert(action != MediaAction.seek || position != null),
      assert(
        (action != MediaAction.shuffle && action != MediaAction.repeat) ||
            isEnabled != null,
      );

  /// What to do.
  final MediaAction action;

  /// Where to seek to, for [MediaAction.seek].
  final Duration? position;

  /// The new value, for [MediaAction.shuffle] and [MediaAction.repeat].
  final bool? isEnabled;

  @override
  String toString() =>
      "MediaCommand(${action.name}"
      "${position == null ? "" : ", $position"}"
      "${isEnabled == null ? "" : ", $isEnabled"})";
}

/// An audio focus change reported by the OS.
enum AudioFocusEvent {
  /// Another app plays a short sound (navigation, notification): play
  /// quieter until [duckEnd].
  duckBegin,

  /// The short sound ended: back to the user's volume.
  duckEnd,

  /// Another app took focus for a while (a call, a video): pause, and resume
  /// at [pauseEnd].
  pauseBegin,

  /// The interruption that paused playback ended.
  pauseEnd,

  /// Another app took focus with no promise to give it back: pause and stay
  /// paused.
  unknownBegin,

  /// The open-ended interruption ended. Playback stays paused.
  unknownEnd,

  /// Headphones were unplugged or a Bluetooth output disconnected: pause.
  becomingNoisy,
}

/// [MediaSession] for platforms without one (the web until Phase 6) and for
/// the tools, which must never appear on the desktop session bus.
final class NoMediaSession implements MediaSession {
  /// Creates the no-op session.
  const NoMediaSession();

  @override
  bool get isAvailable => false;

  @override
  Duration? get positionRefreshInterval => null;

  @override
  Stream<MediaCommand> get commands => const Stream.empty();

  @override
  Stream<AudioFocusEvent> get focusEvents => const Stream.empty();

  @override
  Future<void> start() async {}

  @override
  Future<void> setNowPlaying(NowPlaying? item) async {}

  @override
  Future<void> setPlayback(MediaPlaybackState state) async {}

  @override
  Future<bool> requestFocus() async => true;

  @override
  Future<void> dispose() async {}
}
