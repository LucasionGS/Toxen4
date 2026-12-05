import "dart:async";

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_tabs.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/song_library.dart";
import "../../toxen/statistics.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "app_version.dart";
import "duration_loader.dart";

enum _AboutTab {
  statistics("Statistics"),
  technical("Technical Details"),
  credits("Credits"),
  dependencies("Dependencies");

  const _AboutTab(this.title);

  final String title;
}

/// The About section: statistics, technical details, credits and
/// dependencies (Toxen3 `AboutSection.tsx`; `NAV-17`, `LIB-27`).
///
/// Reads services with `ToxenScope.of(context)`.
class AboutSection extends StatefulWidget {
  /// Creates the widget.
  const AboutSection({super.key});

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  _AboutTab _tab = _AboutTab.statistics;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    return SingleChildScrollView(
      padding: SidepanelSection.paddingOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Toxen About & Statistics", style: text.h1),
          const SizedBox(height: 16),
          ToxenTabs(
            wrap: true,
            tabs: [
              for (final tab in _AboutTab.values) ToxenTab(label: tab.title),
            ],
            selectedIndex: _tab.index,
            onChanged: (index) =>
                setState(() => _tab = _AboutTab.values[index]),
          ),
          switch (_tab) {
            _AboutTab.statistics => const _StatisticsTab(),
            _AboutTab.technical => const _TechnicalTab(),
            _AboutTab.credits => const _CreditsTab(),
            _AboutTab.dependencies => const _DependenciesTab(),
          },
        ],
      ),
    );
  }
}

/// A `p` of the panel.
class _Line extends StatelessWidget {
  const _Line(this.children);

  final List<InlineSpan> children;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text.rich(TextSpan(style: text.paragraph, children: children)),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.isSub = false});

  final String title;
  final bool isSub;

  @override
  Widget build(BuildContext context) {
    final text = context.toxenText;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(title, style: isSub ? text.h3 : text.h2),
    );
  }
}

InlineSpan _code(BuildContext context, String value) =>
    TextSpan(text: value, style: context.toxenText.code);

InlineSpan _link(BuildContext context, String label) => TextSpan(
  text: label,
  style: TextStyle(
    color: context.toxenColors.accentColor,
    decoration: TextDecoration.underline,
    decorationColor: context.toxenColors.accentColor,
  ),
);

//#region Statistics

class _StatisticsTab extends StatefulWidget {
  const _StatisticsTab();

  @override
  State<_StatisticsTab> createState() => _StatisticsTabState();
}

class _StatisticsTabState extends State<_StatisticsTab> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Playing time counts once a second and has no change signal.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadDurations() async {
    final engine = ToxenScope.of(context).player.engine;
    final result = await DurationLoadJob.start(engine, SongLibrary.songs);
    if (result.isReadOnly) {
      Notify.warn(
        "The library is read-only, so measured lengths can't be saved. "
        "They are saved the first time each song plays.",
      );
    } else if (result.skipped > 0) {
      Notify.warn(
        "${result.skipped} songs couldn't be measured now. Their length is "
        "saved the first time they play.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SongLibrary.listenable,
      builder: (context, _) {
        final songs = SongLibrary.songs;
        var total = Duration.zero;
        var missing = 0;
        for (final song in songs) {
          final duration = song.duration;
          if (duration == null) {
            missing++;
          } else {
            total += duration;
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Heading("Statistics"),
            _Line([
              TextSpan(text: "Toxen launched ${Statistics.timesOpened} times"),
            ]),
            _Line([TextSpan(text: "${songs.length} total tracks")]),
            _Line([TextSpan(text: "${Statistics.songsPlayed} tracks played")]),
            _Line([
              TextSpan(
                text: "${_timestamp(Statistics.timePlayed)} time played",
              ),
            ]),
            _Line([TextSpan(text: "${_literal(total)} total track duration")]),
            ValueListenableBuilder<String?>(
              valueListenable: DurationLoadJob.progress,
              builder: (context, progress, _) {
                final isLoading = progress != null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (missing > 0 || isLoading)
                      ToxenButton(
                        label: isLoading
                            ? "Loading..."
                            : "Load $missing missing durations",
                        onPressed: isLoading
                            ? null
                            : () => unawaited(_loadDurations()),
                      ),
                    if (isLoading)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: _Line([TextSpan(text: progress)]),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  /// `mm:ss`, or `hh:mm:ss` from one hour on (Toxen3 `Time.toTimestamp`).
  static String _timestamp(Duration time) {
    String two(int value) => value.toString().padLeft(2, "0");
    final seconds = time.inSeconds % 60;
    final minutes = time.inMinutes % 60;
    return time.inHours > 0
        ? "${two(time.inHours)}:${two(minutes)}:${two(seconds)}"
        : "${two(minutes)}:${two(seconds)}";
  }

  /// `1 hours, 2 min, 3 sec` (Toxen3 `Time.toTimestampLiteral`).
  static String _literal(Duration time) {
    var value = "${time.inSeconds % 60} sec";
    if (time.inMinutes % 60 > 0) value = "${time.inMinutes % 60} min, $value";
    if (time.inHours > 0) value = "${time.inHours} hours, $value";
    return value;
  }
}

//#endregion

class _TechnicalTab extends StatelessWidget {
  const _TechnicalTab();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Heading("Technical Details"),
        _Line([
          const TextSpan(text: "Toxen Version: "),
          _code(context, appVersion),
        ]),
        _Line([
          const TextSpan(text: "Platform: "),
          _code(context, defaultTargetPlatform.name),
        ]),
        _Line([
          const TextSpan(
            text:
                "Toxen is an open source project. You can find the source "
                "code on ",
          ),
          _link(context, "GitHub"),
          const TextSpan(text: " ($sourceUrl)."),
        ]),
      ],
    );
  }
}

class _CreditsTab extends StatelessWidget {
  const _CreditsTab();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Heading("Credits"),
        _Line([
          const TextSpan(text: "Developed by "),
          _link(context, "Lucasion"),
        ]),
        _Line([
          const TextSpan(text: "Toxen logo designed by "),
          _link(context, "Rubberducky"),
        ]),
      ],
    );
  }
}

class _DependenciesTab extends StatelessWidget {
  const _DependenciesTab();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Heading("Packages used"),
        const _Heading("Dependencies", isSub: true),
        for (final entry in appDependencies.entries)
          _Line([
            TextSpan(text: "${entry.key}: "),
            _code(context, entry.value),
          ]),
        const _Heading("Developer dependencies", isSub: true),
        for (final entry in appDevDependencies.entries)
          _Line([
            TextSpan(text: "${entry.key}: "),
            _code(context, entry.value),
          ]),
      ],
    );
  }
}
