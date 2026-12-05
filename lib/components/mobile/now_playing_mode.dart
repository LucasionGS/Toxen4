import "../../toxen/settings.dart";

/// The view of the mobile Now playing screen: the song's cover, the live
/// background with the visualizer, or the synced lyrics.
enum NowPlayingMode {
  /// The large cover with the controls under it. The default.
  cover,

  /// The live background and the visualizer behind the controls.
  visualizer,

  /// The song's subtitles as a scrolling lyrics view.
  lyrics;

  /// The mode saved in the `nowPlayingMode` setting; [cover] when it holds
  /// anything else.
  static NowPlayingMode get saved {
    final name = Settings.get(SettingKeys.nowPlayingMode);
    return values.firstWhere((mode) => mode.name == name, orElse: () => cover);
  }

  /// Saves this mode in the `nowPlayingMode` setting.
  void save() => Settings.set(SettingKeys.nowPlayingMode, name);
}
