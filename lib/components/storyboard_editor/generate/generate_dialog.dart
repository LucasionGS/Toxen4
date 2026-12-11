import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_alert.dart";
import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_color_input.dart";
import "../../../theme/kit/toxen_modal.dart";
import "../../../theme/kit/toxen_segmented.dart";
import "../../../theme/kit/toxen_surfaces.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_layout_scope.dart";
import "../../../theme/toxen_metrics.dart";
import "../../../theme/toxen_text_styles.dart";
import "../../../toxen/settings_resolver.dart";
import "../../../toxen/song.dart";
import "../../../toxen/storyboard/storyboard_generator.dart";
import "../../subtitles/css_color.dart";
import "../storyboard_editor_session.dart";
import "storyboard_generation.dart";

/// The colour the dialog starts with when the song has no usable visualizer
/// colour, the generator's own default.
const _fallbackColor = Color(0xFF40A0FF);

/// The song's visualizer colour as the settings resolve it (the song, then
/// the playlist, then the global setting), which the generated section
/// colours are derived from.
Color _songColor(Song song) {
  final value = SettingsResolver.explain(
    ResolverKeys.visualizerColor,
    SettingsResolverContext(song: song),
  ).value;
  return parseSubtitleColor(value) ?? _fallbackColor;
}

/// Opens the "Generate storyboard" dialog for [session]: a modal on desktop
/// and a bottom sheet on phones (`ToxenLayoutScope.isMobileOf`).
///
/// Each roll is applied to the editor at once and replaces the one before,
/// so closing the dialog leaves one undo step "Generate storyboard". The
/// "Discard" button puts the storyboard back as it was.
///
/// [prepared] is a generation that was set up beforehand, which the parity
/// screens use to show the dialog after a roll.
Future<void> showGenerateStoryboard(
  BuildContext context,
  StoryboardEditorSession session, {
  StoryboardGeneration? prepared,
}) async {
  final generation =
      prepared ??
      StoryboardGeneration(
        session: session,
        baseColor: _songColor(session.host.song),
      );
  try {
    if (ToxenLayoutScope.isMobileOf(context)) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: const Color(0x00000000),
        barrierColor: const Color(0xB3000000),
        builder: (context) => _GenerateSheet(generation: generation),
      );
    } else {
      await showToxenModal<void>(
        context,
        title: "Generate storyboard",
        builder: (context) => GenerateForm(generation: generation),
        footerBuilder: (context) => GenerateButtons(generation: generation),
      );
    }
  } finally {
    generation.finish();
    generation.dispose();
  }
}

class _GenerateSheet extends StatelessWidget {
  const _GenerateSheet({required this.generation});

  final StoryboardGeneration generation;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ToxenSurfaces.dropdownFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(ToxenMetrics.radiusMobileSheet),
        ),
        border: Border(top: BorderSide(color: colors.accentColorDim)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(
              "Generate storyboard",
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            GenerateForm(generation: generation, isTouch: true),
            GenerateButtons(generation: generation),
          ],
        ),
      ),
    );
  }
}

/// The options of [generation] and what it is doing: intensity, effect
/// families, base colour, what to do with existing events, the tempo grid,
/// and the progress, summary or error.
class GenerateForm extends StatelessWidget {
  /// Creates the form.
  const GenerateForm({
    super.key,
    required this.generation,
    this.isTouch = false,
  });

  /// The generation the form edits.
  final StoryboardGeneration generation;

  /// Whether to use touch-sized controls.
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: generation,
      builder: (context, _) {
        if (!generation.session.canAnalyze) {
          return const ToxenAlert(
            kind: ToxenAlertKind.warning,
            message: "Analysing a song needs the desktop or mobile app.",
          );
        }
        final isBusy = generation.status == GenerationStatus.analysing;
        final minHeight = isTouch ? 48.0 : 36.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(
              "Builds pulses, colour changes and lasers from the song's beat "
              "and loudness.",
              style: context.toxenText.help.copyWith(fontSize: 13),
            ),
            _Status(generation: generation),
            _Labelled(
              label: "Intensity",
              child: ToxenSegmented<StoryboardGeneratorIntensity>(
                expand: true,
                minSegmentHeight: minHeight,
                value: generation.intensity,
                segments: const [
                  ToxenSegment(
                    value: StoryboardGeneratorIntensity.calm,
                    label: "Calm",
                  ),
                  ToxenSegment(
                    value: StoryboardGeneratorIntensity.balanced,
                    label: "Balanced",
                  ),
                  ToxenSegment(
                    value: StoryboardGeneratorIntensity.intense,
                    label: "Intense",
                  ),
                ],
                onChanged: isBusy
                    ? null
                    : (value) =>
                          generation.update(() => generation.intensity = value),
              ),
            ),
            _Labelled(
              label: "Effects",
              child: _EffectGrid(
                children: [
                  _Effect(
                    label: "Beat pulses",
                    value: generation.beatPulses,
                    isBusy: isBusy,
                    onChanged: (value) =>
                        generation.update(() => generation.beatPulses = value),
                  ),
                  _Effect(
                    label: "Corner pulses",
                    value: generation.cornerPulses,
                    isBusy: isBusy,
                    onChanged: (value) => generation.update(
                      () => generation.cornerPulses = value,
                    ),
                  ),
                  _Effect(
                    label: "Colour changes",
                    value: generation.colorChanges,
                    isBusy: isBusy,
                    onChanged: (value) => generation.update(
                      () => generation.colorChanges = value,
                    ),
                  ),
                  _Effect(
                    label: "Dim and visualizer changes",
                    value: generation.intensityChanges,
                    isBusy: isBusy,
                    onChanged: (value) => generation.update(
                      () => generation.intensityChanges = value,
                    ),
                  ),
                  _Effect(
                    label: "Lasers",
                    value: generation.lasers,
                    isBusy: isBusy,
                    onChanged: (value) =>
                        generation.update(() => generation.lasers = value),
                  ),
                ],
              ),
            ),
            ToxenColorInput(
              label: "Base colour",
              value: generation.baseColor,
              onChanged: (value) =>
                  generation.update(() => generation.baseColor = value),
            ),
            if (generation.hasExistingEvents)
              _Labelled(
                label: "Existing events",
                child: ToxenSegmented<bool>(
                  expand: true,
                  minSegmentHeight: minHeight,
                  value: generation.replaceExisting,
                  segments: const [
                    ToxenSegment(value: false, label: "Add to what's there"),
                    ToxenSegment(value: true, label: "Replace everything"),
                  ],
                  onChanged: isBusy
                      ? null
                      : (value) => generation.update(
                          () => generation.replaceExisting = value,
                        ),
                ),
              ),
            ToxenCheckbox(
              label: "Set the tempo grid from the song",
              value: generation.setTempo,
              enabled: !isBusy,
              onChanged: (value) =>
                  generation.update(() => generation.setTempo = value),
            ),
          ],
        );
      },
    );
  }
}

/// A bold accent label over a control, like the tempo panel's.
class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.toxenColors.accentColor,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        child,
      ],
    );
  }
}

/// [children] in two columns when there is room, else in one.
class _EffectGrid extends StatelessWidget {
  const _EffectGrid({required this.children});

  final List<Widget> children;

  static const _twoColumnWidth = 420.0;
  static const _gap = 16.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= _twoColumnWidth ? 2 : 1;
        final width = (constraints.maxWidth - _gap * (columns - 1)) / columns;
        return Wrap(
          spacing: _gap,
          runSpacing: 8,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

class _Effect extends StatelessWidget {
  const _Effect({
    required this.label,
    required this.value,
    required this.isBusy,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final bool isBusy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ToxenCheckbox(
      label: label,
      value: value,
      enabled: !isBusy,
      onChanged: onChanged,
    );
  }
}

/// The progress bar while analysing, the summary after a roll and the error
/// after a failure.
class _Status extends StatelessWidget {
  const _Status({required this.generation});

  final StoryboardGeneration generation;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    switch (generation.status) {
      case GenerationStatus.idle:
        return const SizedBox.shrink();
      case GenerationStatus.analysing:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            LinearProgressIndicator(
              value: generation.progress > 0 ? generation.progress : null,
              color: colors.accentColor,
              backgroundColor: colors.accentColorDim,
            ),
            Text("Analysing the song...", style: context.toxenText.help),
          ],
        );
      case GenerationStatus.ready:
        return ToxenAlert(
          kind: ToxenAlertKind.success,
          message: generation.summary ?? "",
        );
      case GenerationStatus.failed:
        return ToxenAlert(
          kind: ToxenAlertKind.error,
          message: generation.error ?? "The analysis failed.",
        );
    }
  }
}

/// The dialog's buttons for the state [generation] is in. They close the
/// dialog (`Navigator.pop`) themselves.
class GenerateButtons extends StatelessWidget {
  /// Creates the buttons.
  const GenerateButtons({super.key, required this.generation});

  /// The generation the buttons drive.
  final StoryboardGeneration generation;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: generation,
      builder: (context, _) {
        final navigator = Navigator.of(context);
        final buttons = <Widget>[];
        if (!generation.session.canAnalyze) {
          buttons.add(
            ToxenButton(
              label: "Close",
              variant: ToxenButtonVariant.outline,
              onPressed: navigator.pop,
            ),
          );
        } else {
          switch (generation.status) {
            case GenerationStatus.idle:
            case GenerationStatus.failed:
              buttons
                ..add(
                  ToxenButton(
                    label: "Cancel",
                    variant: ToxenButtonVariant.outline,
                    onPressed: navigator.pop,
                  ),
                )
                ..add(
                  ToxenButton(
                    label: generation.status == GenerationStatus.failed
                        ? "Try again"
                        : "Generate",
                    icon: "wand",
                    variant: ToxenButtonVariant.filled,
                    autofocus: true,
                    onPressed: generation.generate,
                  ),
                );
            case GenerationStatus.analysing:
              buttons.add(
                ToxenButton(
                  label: "Cancel",
                  variant: ToxenButtonVariant.outline,
                  onPressed: generation.cancel,
                ),
              );
            case GenerationStatus.ready:
              buttons
                ..add(
                  ToxenButton(
                    label: "Discard",
                    variant: ToxenButtonVariant.outline,
                    onPressed: () {
                      generation.discard();
                      navigator.pop();
                    },
                  ),
                )
                ..add(
                  ToxenButton(
                    label: "Try another",
                    icon: "arrows-shuffle",
                    variant: ToxenButtonVariant.light,
                    onPressed: generation.reroll,
                  ),
                )
                ..add(
                  ToxenButton(
                    label: "Done",
                    variant: ToxenButtonVariant.filled,
                    autofocus: true,
                    onPressed: navigator.pop,
                  ),
                );
          }
        }
        return Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        );
      },
    );
  }
}
