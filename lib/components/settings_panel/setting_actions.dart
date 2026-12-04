import "dart:async";

import "../../toxen/settings.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// Sets [key] to [value] and saves `settings.json` at once (Toxen3
/// `Settings.apply(…, true)`).
///
/// A failed save is shown as an error toast. Use [previewSetting] while a
/// slider or a colour picker is still being dragged, then [commitSettings].
void applySetting<T>(SettingKey<T> key, T value) {
  Settings.set(key, value);
  unawaited(commitSettings());
}

/// Sets [key] to [value] without saving, so the app reacts while a control
/// is dragged. Saving is [commitSettings]'s job.
void previewSetting<T>(SettingKey<T> key, T value) => Settings.set(key, value);

/// Saves `settings.json`, showing an error toast when it fails.
Future<void> commitSettings() async {
  try {
    await Settings.save();
  } on SettingsException catch (error) {
    Notify.error(error.message);
  }
}
