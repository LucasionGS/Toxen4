import "package:flutter/foundation.dart";

import "src/rust/api/ping.dart" as native;
import "src/rust/frb_generated.dart";
import "toxen/audio/audio_engine.dart";
import "toxen/audio/soloud_audio_engine.dart";
import "toxen/platform/audio_file_picker.dart";
import "toxen/platform/system_audio_file_picker.dart";

/// Result of one startup step, shown on the loading screen and in diagnostics.
class StartupStep {
  /// Creates a step result. [error] is `null` when the step succeeded.
  const StartupStep(this.name, {this.detail, this.error});

  /// Short label of the step, such as "Rust".
  final String name;

  /// What the step reported when it succeeded.
  final String? detail;

  /// Why the step failed, or `null` if it succeeded.
  final String? error;

  /// Whether the step completed without an error.
  bool get isSuccess => error == null;
}

/// Everything [bootstrap] set up, handed to the root widget.
class StartupResult {
  /// Creates a result from the engine that was initialised and the outcome of every step.
  const StartupResult({
    required this.audioEngine,
    required this.audioFilePicker,
    required this.steps,
  });

  /// The audio engine, initialised if its step succeeded.
  final AudioEngine audioEngine;

  /// Opens the file dialog on this platform.
  final AudioFilePicker audioFilePicker;

  /// Outcome of each startup step, in the order they ran.
  final List<StartupStep> steps;
}

/// Runs the startup steps. Each step is caught on its own, so one failure doesn't stop the app from opening.
Future<StartupResult> bootstrap() async {
  final steps = <StartupStep>[];
  final audioEngine = SoloudAudioEngine();

  steps.add(
    await _runStep("Rust", () async {
      await RustLib.init();
      return native.ping();
    }),
  );
  steps.add(
    await _runStep("Audio", () async {
      await audioEngine.init();
      return "${audioEngine.name} ready";
    }),
  );

  return StartupResult(
    audioEngine: audioEngine,
    audioFilePicker: const SystemAudioFilePicker(),
    steps: steps,
  );
}

Future<StartupStep> _runStep(
  String name,
  Future<String> Function() step,
) async {
  try {
    final detail = await step();
    debugPrint("[startup] $name: $detail");
    return StartupStep(name, detail: detail);
  } catch (error) {
    debugPrint("[startup] $name failed: $error");
    return StartupStep(name, error: error.toString());
  }
}
