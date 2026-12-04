import "package:material_ui/material_ui.dart";

/// Audio effects and crossfade settings (`SET-65`–`SET-71`): enable switch,
/// reverb, echo, bass boost and 3D sliders, crossfade switch and length.
///
/// Reads and writes [Settings] only; [MusicPlayerController] applies the
/// changes to the engine. Rebuilds on `Settings.listenable`.
class EffectsPanel extends StatelessWidget {
  /// Creates the panel.
  const EffectsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO(builder): ListenableBuilder(Settings.listenable) with switches and
    // sliders; Settings.set + Settings.scheduleSave on change.
    return const Placeholder();
  }
}
