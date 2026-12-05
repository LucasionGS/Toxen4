import "../../src/rust/api/discord.dart" as native;
import "../toxen_exception.dart";
import "discord_presence.dart";

/// [DiscordPresence] over the `toxen_discord` Rust crate, which talks to the
/// Discord desktop app's IPC socket. Needs `RustLib.init()` to have run.
final class RustDiscordPresence implements DiscordPresence {
  /// Creates the implementation.
  const RustDiscordPresence();

  @override
  bool get isAvailable => true;

  @override
  Future<void> connect(String applicationId) =>
      _run(() => native.discordConnect(applicationId: applicationId));

  @override
  Future<void> setActivity(PresenceActivity activity) => _run(
    () => native.discordSetActivity(
      activity: native.DiscordActivity(
        kind: switch (activity.kind) {
          PresenceKind.listening => native.DiscordActivityKind.listening,
          PresenceKind.watching => native.DiscordActivityKind.watching,
        },
        details: activity.details,
        state: activity.state,
        startTimestamp: activity.startTimestamp,
        largeImage: activity.largeImage,
        largeText: activity.largeText,
        buttonLabel: activity.buttonLabel,
        buttonUrl: activity.buttonUrl,
      ),
    ),
  );

  @override
  Future<void> disconnect() async {
    try {
      await native.discordDisconnect();
    } on Object {
      // Closing is best effort; Discord drops the activity with the socket
    }
  }

  /// Runs [call] and turns what Rust throws into a [DiscordException].
  Future<void> _run(Future<void> Function() call) async {
    try {
      await call();
    } on Object catch (error) {
      throw DiscordException(error.toString(), cause: error);
    }
  }
}
