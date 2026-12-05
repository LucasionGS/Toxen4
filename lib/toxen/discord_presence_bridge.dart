import "dart:async";

import "package:flutter/foundation.dart";

import "media_formats.dart";
import "platform/discord_presence.dart";
import "settings.dart";
import "song.dart";
import "toxen_exception.dart";

/// What [DiscordPresenceBridge] needs from the player.
/// `MusicPlayerController` implements it; tests use a fake.
abstract interface class DiscordPresencePlayer implements Listenable {
  /// The song playing or paused, or `null`.
  Song? get current;

  /// Whether a song is playing (not paused or stopped).
  bool get isPlaying;

  /// Length of the current song, or [Duration.zero] while it loads.
  Duration get duration;

  /// Playback position of the current song.
  ValueListenable<Duration> get position;
}

/// Shows what the player is doing as the user's Discord rich presence
/// (`DIS-01` to `DIS-05`), the way Toxen3's `Discord.ts` does.
///
/// An update goes out when the song changes, on play and pause, and when the
/// position jumps (a seek, once it settles, or a repeat restarting the song).
/// Updates never run at the same time: one that arrives during another is
/// merged into a single follow-up that reads the then-current state.
///
/// Failure guard: an update that can't reach Discord, or whose song never
/// reports a length within [maxWaitAttempts] x [waitInterval], is a failed
/// round. After [maxFailedRounds] failed rounds in a row the bridge stops
/// trying until the app restarts, so a Discord that isn't running costs
/// nothing. A round that gets through resets the count.
///
/// Pure logic over [DiscordPresencePlayer] and [DiscordPresence].
class DiscordPresenceBridge {
  /// Creates a bridge from [player] to [presence].
  ///
  /// [largeText] is the tooltip of the large image (Toxen's version).
  /// [isEnabled] and [isDetailed] read the `discordPresence` and
  /// `discordPresenceDetailed` settings (default: [Settings]);
  /// [settingChanges] emits the key of every changed setting (default:
  /// `Settings.events.changed`). [clock] replaces `DateTime.now` and [wait]
  /// replaces `Future.delayed` in tests. Call [start] to begin.
  DiscordPresenceBridge({
    required this.player,
    required this.presence,
    required this.largeText,
    bool Function()? isEnabled,
    bool Function()? isDetailed,
    this.settingChanges,
    this.seekSettleDelay = defaultSeekSettleDelay,
    DateTime Function()? clock,
    Future<void> Function(Duration duration)? wait,
  }) : _isEnabled =
           isEnabled ?? (() => Settings.get(SettingKeys.discordPresence)),
       _isDetailed =
           isDetailed ??
           (() => Settings.get(SettingKeys.discordPresenceDetailed)),
       _clock = clock ?? DateTime.now,
       _wait = wait ?? Future<void>.delayed;

  /// Toxen's Discord application (`DesktopController.tsx`).
  static const applicationId = "647178364511191061";

  /// Key of the large image uploaded to the Discord application.
  static const largeImage = "toxen";

  /// Label and URL of the button on the presence.
  static const buttonLabel = "Get Toxen";
  static const buttonUrl = "https://toxen.net";

  /// How long a song may take to report its length: [maxWaitAttempts] checks
  /// [waitInterval] apart.
  static const maxWaitAttempts = 30;
  static const waitInterval = Duration(milliseconds: 100);

  /// Failed rounds in a row after which the bridge gives up until restart.
  static const maxFailedRounds = 5;

  /// A position this far off the extrapolated one counts as a jump.
  static const jumpTolerance = Duration(milliseconds: 1500);

  /// The default [seekSettleDelay].
  static const defaultSeekSettleDelay = Duration(milliseconds: 400);

  /// The player shown on Discord.
  final DiscordPresencePlayer player;

  /// The Discord connection.
  final DiscordPresence presence;

  /// How long the position must stay put after a jump before it is sent, so
  /// dragging the progress bar sends one update when it settles.
  final Duration seekSettleDelay;

  /// Tooltip of the large image.
  final String largeText;

  final bool Function() _isEnabled;
  final bool Function() _isDetailed;

  /// Emits the key of every changed setting, or `null` to ignore changes.
  final Stream<String>? settingChanges;

  final DateTime Function() _clock;
  final Future<void> Function(Duration duration) _wait;

  final _errors = StreamController<String>.broadcast();

  /// Sentences for the user when Discord stopped accepting the presence
  /// while connected. Not emitted when Discord simply isn't running.
  Stream<String> get errors => _errors.stream;

  StreamSubscription<String>? _settingsSubscription;
  Timer? _seekTimer;
  bool _isStarted = false;
  bool _isDisposed = false;
  bool _isRunning = false;
  bool _hasPending = false;
  bool _isConnected = false;

  /// What Discord shows now, to skip a resend of the same thing. `null`
  /// when nothing was sent on this connection.
  PresenceActivity? _lastSent;
  int _failedRounds = 0;

  // What the last trigger check saw
  String? _seenUid;
  bool _seenPlaying = false;

  // Where the position was when it last was sent or checked
  Duration _expectedPosition = Duration.zero;
  DateTime _expectedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Whether the bridge stopped trying after too many failed rounds.
  bool get hasGivenUp => _failedRounds >= maxFailedRounds;

  /// Starts mirroring. Sends the first update at once.
  void start() {
    if (_isStarted || _isDisposed) return;
    _isStarted = true;
    player.addListener(_onPlayerChanged);
    player.position.addListener(_onPositionChanged);
    _settingsSubscription = settingChanges?.listen(_onSettingChanged);
    _seenUid = player.current?.uid;
    _seenPlaying = player.isPlaying;
    _noteSent();
    _requestUpdate();
  }

  /// Stops mirroring and removes the presence from Discord.
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _seekTimer?.cancel();
    if (_isStarted) {
      player.removeListener(_onPlayerChanged);
      player.position.removeListener(_onPositionChanged);
    }
    await _settingsSubscription?.cancel();
    await _errors.close();
    _isConnected = false;
    await presence.disconnect();
  }

  //#region Triggers

  void _onPlayerChanged() {
    final uid = player.current?.uid;
    final isPlaying = player.isPlaying;
    if (uid == _seenUid && isPlaying == _seenPlaying) return;
    _seenUid = uid;
    _seenPlaying = isPlaying;
    _seekTimer?.cancel();
    _requestUpdate();
  }

  void _onPositionChanged() {
    final now = _clock();
    final position = player.position.value;
    final expected = player.isPlaying
        ? _expectedPosition + now.difference(_expectedAt)
        : _expectedPosition;
    final isJump = (position - expected).abs() > jumpTolerance;
    _expectedPosition = position;
    _expectedAt = now;
    if (!isJump) return;
    // Each step of a drag restarts the timer, so one update goes out once
    // the position stops moving
    _seekTimer?.cancel();
    _seekTimer = Timer(seekSettleDelay, _requestUpdate);
  }

  void _onSettingChanged(String key) {
    if (key != SettingKeys.discordPresence.name &&
        key != SettingKeys.discordPresenceDetailed.name) {
      return;
    }
    _requestUpdate();
  }

  void _noteSent() {
    _expectedPosition = player.position.value;
    _expectedAt = _clock();
  }

  //#endregion

  //#region Updates

  /// Runs an update, or marks one as wanted when one is running.
  void _requestUpdate() {
    if (_isDisposed) return;
    if (_isRunning) {
      _hasPending = true;
      return;
    }
    unawaited(_runUpdates());
  }

  Future<void> _runUpdates() async {
    _isRunning = true;
    try {
      do {
        _hasPending = false;
        await _update();
      } while (_hasPending && !_isDisposed);
    } finally {
      _isRunning = false;
    }
  }

  /// One round: connect, wait for the song's length, send the activity.
  Future<void> _update() async {
    if (hasGivenUp) return;

    if (!_isEnabled()) {
      if (_isConnected) {
        _isConnected = false;
        await presence.disconnect();
      }
      return;
    }
    if (player.current == null) return;

    if (!_isConnected) {
      try {
        await presence.connect(applicationId);
      } on Object catch (error) {
        debugPrint("[discord] ${_describe(error)}");
        _failRound();
        return;
      }
      _isConnected = true;
      _lastSent = null;
      if (_isDisposed) {
        _isConnected = false;
        await presence.disconnect();
        return;
      }
    }

    // A song that is still loading has no length yet
    var attempts = 0;
    while (player.duration <= Duration.zero) {
      if (++attempts > maxWaitAttempts) {
        debugPrint("[discord] The song never reported its length.");
        _failRound();
        return;
      }
      await _wait(waitInterval);
      if (_isDisposed || !_isEnabled()) return;
    }

    final song = player.current;
    if (song == null || _isDisposed) return;
    final activity = activityFor(song);
    if (activity == _lastSent) {
      _noteSent();
      return;
    }
    try {
      await presence.setActivity(activity);
      _lastSent = activity;
      _failedRounds = 0;
      _noteSent();
    } on Object catch (error) {
      final message = _describe(error);
      debugPrint("[discord] $message");
      // Discord closed the connection or stopped accepting it
      _isConnected = false;
      _failRound();
      if (!_errors.isClosed) _errors.add("Discord error: $message");
    }
  }

  static String _describe(Object error) =>
      error is ToxenException ? error.message : error.toString();

  void _failRound() {
    if (_failedRounds < maxFailedRounds) _failedRounds++;
    if (hasGivenUp) {
      debugPrint(
        "[discord] Presence disabled after $maxFailedRounds failed attempts. "
        "Restart Toxen to try again.",
      );
    }
  }

  /// The activity for [song] from the player's state now (`DIS-02`,
  /// `DIS-03`).
  @visibleForTesting
  PresenceActivity activityFor(Song song) {
    final isVideo = _isVideo(song);
    final isPlaying = player.isPlaying;
    String details = isVideo ? "Watching a video" : "Listening to a song";
    String? state;
    int? startTimestamp;
    if (_isDetailed()) {
      if (isPlaying) {
        final startedAt =
            _clock().millisecondsSinceEpoch -
            player.position.value.inMilliseconds;
        startTimestamp = (startedAt / 1000).floor();
      }
      details =
          "${isPlaying ? "" : "(Paused) "}"
          "${isVideo ? "Watching " : "Listening to "}${song.displayName}";
      final source = song.source;
      if (source != null && source.isNotEmpty) state = "From $source";
    }
    return PresenceActivity(
      kind: isVideo ? PresenceKind.watching : PresenceKind.listening,
      details: _fit(details),
      state: state == null ? null : _fit(state),
      startTimestamp: startTimestamp,
      largeImage: largeImage,
      largeText: largeText,
      buttonLabel: buttonLabel,
      buttonUrl: buttonUrl,
    );
  }

  /// Discord rejects `details` and `state` longer than this.
  static const maxTextLength = 128;

  /// [text] cut to [maxTextLength] UTF-16 code units, ending in an ellipsis.
  /// Never cuts an emoji in two.
  static String _fit(String text) {
    if (text.length <= maxTextLength) return text;
    final kept = StringBuffer();
    var length = 0;
    for (final rune in text.runes) {
      final width = rune > 0xFFFF ? 2 : 1;
      if (length + width > maxTextLength - 1) break;
      kept.writeCharCode(rune);
      length += width;
    }
    return "$kept…";
  }

  /// Whether [song]'s media file is a video. A streaming provider's song
  /// never is (`Song.isVideo`).
  static bool _isVideo(Song song) {
    if (song.provider?["id"] != null) return false;
    final media = song.paths.media;
    return media != null && MediaKind.of(media) == MediaKind.video;
  }

  //#endregion
}
