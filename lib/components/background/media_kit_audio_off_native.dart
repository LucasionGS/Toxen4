import "package:media_kit/media_kit.dart";

/// Deselects mpv's audio track (`aid=no`), so mpv never opens an audio
/// output and never asks the OS for audio focus. Native only; the web
/// version is a no-op because the `<video>` element is muted instead.
Future<void> disableVideoAudio(Player player) async {
  final platform = player.platform;
  if (platform is! NativePlayer) return;
  await platform.setProperty("aid", "no");
}
