import "dart:async";
import "dart:typed_data";

import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/generate/generate_dialog.dart";
import "package:toxen/components/storyboard_editor/generate/storyboard_generation.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_controller.dart";
import "package:toxen/toxen/analysis/song_analyzer.dart";
import "package:toxen/toxen/platform/song_pcm_source.dart";
import "package:toxen/toxen/platform/tool_process.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "../../../test/toxen/analysis/synth.dart";
import "../parity_screen.dart";

/// Setups of the storyboard editor screens, by screen id.
///
/// Each opens the editor on the playing fixture song, as Edit song's "Edit
/// storyboard" does. The fixture's media is a `.wav`, so the editor opens
/// with its "Storyboard Warning", which the screens past it continue
/// through. The layout follows the screen's size: the desktop and tablet
/// screens get the wide layout and the phone screens the phone one.
final Map<String, ParitySetUp> storyboardEditorScreens = {
  "j-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  "x-storyboard-warning": (context) async {
    await _openEditor(context, keepWarning: true);
  },
  // The first event selected, so the inspector shows its fields
  "x-storyboard-inspector": (context) async {
    await _openEditor(context, keepWarning: false);
    await _selectFirstEvent(context);
  },
  "m-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  // Selecting a clip opens the inspector sheet at peek
  "m-storyboard-inspector": (context) async {
    await _openEditor(context, keepWarning: false);
    await _selectFirstEvent(context);
  },
  // A phone on its side gets the landscape layout: a preview strip and the
  // inspector as a side sheet
  "l-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  "t-storyboard-editor": (context) async {
    await _openEditor(context, keepWarning: false);
  },
  // The Generate dialog after the first roll, over the fixture's storyboard
  "x-storyboard-generate": (context) async {
    final controller = await _openEditor(context, keepWarning: false);
    final generation = StoryboardGeneration(
      session: controller.session,
      baseColor: const Color(0xFF40A0FF),
    );
    await generation.generate();
    if (!context.context.mounted) return;
    unawaited(
      showGenerateStoryboard(
        context.context,
        controller.session,
        prepared: generation,
      ),
    );
    await context.settle();
  },
  // The timeline after a generated storyboard replaced the fixture's events
  "x-storyboard-generated": (context) async {
    final controller = await _openEditor(context, keepWarning: false);
    final generation = StoryboardGeneration(
      session: controller.session,
      baseColor: const Color(0xFF40A0FF),
    )..replaceExisting = true;
    await generation.generate();
    generation.finish();
    generation.dispose();
    await context.settle();
  },
  // A song without a storyboard offers to generate one
  "x-storyboard-empty": (context) async {
    final controller = await _openEditor(context, keepWarning: false);
    controller.session.state.load(const Storyboard(events: []));
    await context.settle();
  },
};

/// A [SongPcmSource] that hands out a synthesised drum track, so the screens
/// analyse something without decoding any audio.
final class _SynthPcmSource implements SongPcmSource {
  const _SynthPcmSource(this.length);

  /// The length of the track.
  final Duration length;

  @override
  bool get isAvailable => true;

  @override
  Future<SongPcm> decode(
    String path, {
    int sampleRate = SongPcmSource.defaultSampleRate,
    Duration maxLength = SongPcmSource.defaultMaxLength,
    Duration? expectedLength,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final seconds = length.inMilliseconds / 1000;
    final track = synthDrums(
      bpm: 126,
      seconds: seconds,
      backbeat: true,
      parts: [
        (from: 0.0, to: seconds * 0.2, level: 0.25),
        (from: seconds * 0.2, to: seconds * 0.45, level: 1.0),
        (from: seconds * 0.45, to: seconds * 0.65, level: 0.5),
        (from: seconds * 0.65, to: seconds * 0.9, level: 1.0),
        (from: seconds * 0.9, to: seconds, level: 0.25),
      ],
    );
    return SongPcm(Float32List.fromList(track.samples), synthRate);
  }
}

/// Opens the editor on the playing song and waits for its storyboard, then
/// presses Continue on the warning unless [keepWarning]. Its analysis reads
/// a synthesised track as long as the song, 126 BPM with two intense parts.
Future<StoryboardEditorController> _openEditor(
  ParityContext context, {
  required bool keepWarning,
}) async {
  final services = context.services;
  final navigator = Navigator.of(context.context);
  final song = services.player.current;
  if (song == null) {
    throw StateError("The storyboard editor screens need a playing song.");
  }
  final length = services.player.duration;
  await StoryboardEditorController.open(
    services,
    song,
    analyzer: SongAnalyzer(
      _SynthPcmSource(
        length > Duration.zero ? length : const Duration(minutes: 1),
      ),
    ),
  );
  final controller = StoryboardEditorController.active.value;
  if (controller == null) {
    throw StateError("The storyboard editor didn't open.");
  }
  for (var i = 0; i < 50 && !controller.session.isLoaded; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  await context.settle();
  // Continue only closes the modal
  if (!keepWarning) navigator.pop();
  await context.settle();
  return controller;
}

/// Selects the storyboard's first event, as a click on it does.
Future<void> _selectFirstEvent(ParityContext context) async {
  final state = StoryboardEditorController.active.value?.session.state;
  if (state == null || state.document.events.isEmpty) {
    throw StateError("The storyboard editor screens need a first event.");
  }
  state.select(EditorSelection.only(state.document.events.first.id));
  await context.settle();
}
