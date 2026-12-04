/// The alpha values Toxen3 fixes in code rather than in a theme
/// (`Theme.ts` `parseToCSS` and `ThemeStyleTemplate` parsers,
/// `docs/toxen3-design.md` §6.2-6.4).
abstract final class ThemeAlphas {
  /// `--accent-color-dim`.
  static const accentDim = 0.15;

  /// `--accent-color-hover`.
  static const accentHover = 0.25;

  /// `--accent-color-active`.
  static const accentActive = 0.4;

  /// `--surface-bg`.
  static const surfaceBg = 0.05;

  /// `--surface-bg-hover`.
  static const surfaceBgHover = 0.08;

  /// `--surface-bg-active`.
  static const surfaceBgActive = 0.12;

  /// `--border-primary`.
  static const borderPrimary = 0.15;

  /// `--border-secondary`.
  static const borderSecondary = 0.1;

  /// `--player-progress`, which no Toxen3 style sheet reads.
  static const playerProgress = 0.25;

  /// `--shadow-accent`.
  static const shadowAccent = 0.2;

  /// `--success-bg` and the other status backgrounds.
  static const statusBg = 0.1;
}
