/// Sizes of the small controls of the subtitle editor: compact on desktop,
/// 44 dp on touch layouts.
abstract final class SubtitleEditorMetrics {
  /// Width and height of an icon button on touch layouts.
  static const touchButtonSize = 44.0;

  /// Icon size inside a touch icon button.
  static const touchIconSize = 20.0;

  /// Width and height of an icon button in a cue row on desktop.
  static const desktopButtonSize = 28.0;

  /// Icon size inside a desktop cue row button.
  static const desktopIconSize = 16.0;

  /// Box size of an icon button for the layout.
  static double buttonSize({required bool isMobile}) =>
      isMobile ? touchButtonSize : desktopButtonSize;

  /// Icon size of an icon button for the layout.
  static double iconSize({required bool isMobile}) =>
      isMobile ? touchIconSize : desktopIconSize;
}
