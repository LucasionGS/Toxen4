import "../parity_screen.dart";

/// Setups of the screens of subtitles: the overlay and the Subtitles section,
/// by screen id.
final Map<String, ParitySetUp> subtitlesScreens = {
  // Cues of the fixture's lyrics.tst around 81 s: a file-wide style, a cue
  // with colour, bold and two lines, and a style event
  "x-subtitles": (context) async {
    await _showCueAtPlayhead(context);
  },
  "d-subtitles": (context) async {
    await _showCueAtPlayhead(context);
    context.services.shell.openSection("subtitleEditor");
  },
};

/// Waits for the song's subtitles to load, then looks the cue up for the
/// frozen playback position, since no background scene ticks the controller
/// in these screens.
Future<void> _showCueAtPlayhead(ParityContext context) async {
  final services = context.services;
  for (var i = 0; i < 50 && services.subtitles.track == null; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  services.subtitles.tick(services.player.position.value);
}
