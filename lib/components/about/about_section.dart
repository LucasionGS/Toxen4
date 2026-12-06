import "dart:async";

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_tabs.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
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
    return CustomScrollView(
      slivers: [
        SliverSectionHeader(
          title: "Toxen About & Statistics",
          animate: !Settings.get(SettingKeys.lowPerformanceMode),
        ),
        SliverPadding(
          padding: SidepanelSection.paddingOf(context),
          sliver: SliverList.list(
            children: [
              ToxenTabs(
                wrap: true,
                dense: true,
                tabs: [
                  for (final tab in _AboutTab.values)
                    ToxenTab(label: tab.title),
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
        ),
      ],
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
            _StatGrid(
              stats: [
                _Stat("${Statistics.timesOpened}", "Times launched"),
                _Stat("${songs.length}", "Total tracks"),
                _Stat("${Statistics.songsPlayed}", "Tracks played"),
                _Stat(_timestamp(Statistics.timePlayed), "Time played"),
                _Stat(_literal(total), "Total track duration", isWide: true),
              ],
            ),
            const SizedBox(height: 16),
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

/// One figure of the Statistics tab and its label.
@immutable
class _Stat {
  const _Stat(this.value, this.label, {this.isWide = false});

  final String value;
  final String label;

  /// Whether the card takes a whole row, for a long value.
  final bool isWide;
}

/// The statistics as small cards, two to a row.
class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.stats});

  static const _gap = 12.0;

  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final half = (constraints.maxWidth - _gap) / 2;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final stat in stats)
              SizedBox(
                width: stat.isWide ? constraints.maxWidth : half,
                child: _StatCard(stat),
              ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.stat);

  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.secondaryBg,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          border: Border.all(color: colors.borderPrimary),
        ),
        child: Padding(
          padding: EdgeInsets.all(
            ToxenLayoutScope.isMobileOf(context) ? 12 : 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stat.value,
                style: text.h3.copyWith(color: colors.accentColor),
              ),
              const SizedBox(height: 4),
              Text(stat.label, style: text.caption),
            ],
          ),
        ),
      ),
    );
  }
}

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
