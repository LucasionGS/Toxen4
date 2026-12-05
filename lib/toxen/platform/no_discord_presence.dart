import "../toxen_exception.dart";
import "discord_presence.dart";

/// [DiscordPresence] for mobile, web and the tools: not available.
final class NoDiscordPresence implements DiscordPresence {
  /// Creates the implementation.
  const NoDiscordPresence();

  @override
  bool get isAvailable => false;

  @override
  Future<void> connect(String applicationId) => throw _unsupported;

  @override
  Future<void> setActivity(PresenceActivity activity) => throw _unsupported;

  @override
  Future<void> disconnect() async {}

  static const _unsupported = UnsupportedPlatformException(
    "Discord presence is only available in the desktop app.",
  );
}
