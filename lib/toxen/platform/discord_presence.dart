/// Which line Discord shows before the activity: "Listening to" or
/// "Watching".
enum PresenceKind {
  /// "Listening to Toxen" (activity type 2), for audio songs.
  listening,

  /// "Watching Toxen" (activity type 3), for video songs.
  watching,
}

/// A Discord rich presence activity (`DIS-02`, `DIS-03`).
final class PresenceActivity {
  /// Creates an activity.
  const PresenceActivity({
    required this.kind,
    required this.details,
    required this.largeImage,
    required this.largeText,
    this.state,
    this.startTimestamp,
    this.buttonLabel,
    this.buttonUrl,
  });

  /// Listening or watching.
  final PresenceKind kind;

  /// The first line.
  final String details;

  /// The second line, or `null`.
  final String? state;

  /// When the activity started, in Unix seconds, or `null` for none. Discord
  /// shows the time since.
  final int? startTimestamp;

  /// Key of the large image uploaded to the Discord application.
  final String largeImage;

  /// Tooltip of the large image.
  final String largeText;

  /// Label of the one button, or `null` for none.
  final String? buttonLabel;

  /// URL of the one button, or `null` for none.
  final String? buttonUrl;

  @override
  bool operator ==(Object other) =>
      other is PresenceActivity &&
      kind == other.kind &&
      details == other.details &&
      state == other.state &&
      startTimestamp == other.startTimestamp &&
      largeImage == other.largeImage &&
      largeText == other.largeText &&
      buttonLabel == other.buttonLabel &&
      buttonUrl == other.buttonUrl;

  @override
  int get hashCode => Object.hash(
    kind,
    details,
    state,
    startTimestamp,
    largeImage,
    largeText,
    buttonLabel,
    buttonUrl,
  );

  @override
  String toString() => "PresenceActivity($kind, $details, $state)";
}

/// Discord rich presence (`DIS-01` to `DIS-06`): the line under the user's
/// name that says what they are playing.
///
/// `RustDiscordPresence` (`toxen_discord`, over Discord's local IPC socket)
/// on Linux, Windows and macOS; [NoDiscordPresence] on mobile, web and in
/// the tools. Exposed as `ToxenPlatform.discordPresence`. Settings UI checks
/// [isAvailable]; `DiscordPresenceBridge` decides what to show and when.
abstract interface class DiscordPresence {
  /// Whether this platform can show a presence. When `false`, the Discord
  /// settings are hidden and the calls throw.
  bool get isAvailable;

  /// Connects to the Discord desktop app as the application
  /// [applicationId]. Does nothing when already connected.
  ///
  /// Throws a `DiscordException` when Discord isn't running or can't be
  /// reached, and an `UnsupportedPlatformException` when [isAvailable] is
  /// `false`.
  Future<void> connect(String applicationId);

  /// Shows [activity]. Throws a `DiscordException` when not connected or when
  /// Discord closed the connection; the connection is then gone and
  /// [connect] opens a new one.
  Future<void> setActivity(PresenceActivity activity);

  /// Clears the activity and closes the connection. Never throws.
  Future<void> disconnect();
}
