/// What the UI is doing (Toxen3 `ToxenInteractionMode.ts`, `NAV-10`).
enum InteractionMode {
  /// Normal player: panel visible, section reset to Music.
  player,

  /// Storyboard editor (Phase 7): sidepanel hidden.
  storyboardEditor,

  /// Subtitle editor (Phase 7): sidepanel hidden.
  subtitlesEditor,

  /// Theme editor: other sections refuse to open until Save or Cancel.
  themeEditor,
}
