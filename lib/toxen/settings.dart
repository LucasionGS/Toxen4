import "dart:async";
import "dart:collection";
import "dart:convert";

import "package:flutter/foundation.dart";

import "change_signal.dart";
import "json_x.dart";
import "platform/folder_access.dart";
import "setting_keys.dart";
import "settings_migrations.dart";
import "toxen_exception.dart";

export "setting_keys.dart";

/// Toxen's global settings (Toxen3 `Settings`), stored as `settings.json` in
/// the app data folder with Toxen3's `ISettings` keys.
///
/// Static manager. [load] is the one critical startup step: if it fails,
/// startup stops so defaults never overwrite the user's file (`SET-78`).
///
/// The file is kept as a raw JSON map, so keys Toxen4 doesn't know survive a
/// round trip. Defaults aren't written into the file; [get] falls back to
/// [SettingKey.defaultValue]. A key saved as `null` stays `null`. Every save
/// adds `"toxen4": {"formatVersion": 1}`.
abstract final class Settings {
  /// File name in the app data folder.
  static const fileName = "settings.json";

  /// Version of Toxen4's additions, written under `toxen4.formatVersion`.
  static const formatVersion = 1;

  /// Delay between the last [set] and the save [scheduleSave] makes.
  static const saveDelay = Duration(seconds: 1);

  /// Typed events. Subscribe with `Settings.events.changed.listen(...)`.
  static final events = SettingsEvents._();

  /// Notifies on every change, for settings widgets.
  static Listenable get listenable => _signal;
  static final _signal = ChangeSignal();

  /// Notifies only when the stored value of one of [keys] changes, so a
  /// widget that shows a few settings doesn't rebuild on every slider step of
  /// another. Also notifies after [load] and [replaceAll] when one of the
  /// values differs.
  static Listenable listenableFor(Iterable<SettingKey<dynamic>> keys) =>
      _KeyedListenable([for (final key in keys) key.name]);

  //#region State

  static final _data = <String, Object?>{};
  static final _view = UnmodifiableMapView(_data);
  static final _keysByName = {for (final key in SettingKeys.all) key.name: key};
  static FolderAccess? _appData;
  static bool _isLoaded = false;
  static bool _isFirstRun = false;
  static Timer? _saveTimer;

  //#endregion

  /// Whether [load] completed.
  static bool get isLoaded => _isLoaded;

  /// Whether [load] found no `settings.json`, so this is Toxen4's first run
  /// and the Toxen3 import is offered (`docs/PLAN.md` §6.2).
  static bool get isFirstRun => _isFirstRun;

  /// The raw settings, read-only. Keys Toxen4 doesn't model are included.
  static Map<String, Object?> get data => _view;

  /// Loads `settings.json` from [appData] and applies the Toxen3 migrations
  /// in memory (`settings_migrations.dart`), saving when any applied.
  ///
  /// A missing file starts from defaults with `libraryDirectory` set to
  /// [defaultLibraryDirectory]. A file that isn't a JSON object is copied to
  /// `settings.json.corrupt` and defaults are used. Throws a
  /// [SettingsException] when the file exists but can't be read at all, so
  /// startup stops.
  static Future<void> load(
    FolderAccess appData, {
    String? defaultLibraryDirectory,
  }) async {
    final String? text;
    try {
      text = await appData.readText(fileName);
    } catch (error) {
      throw SettingsException(
        "Toxen couldn't read $fileName in ${appData.path}: $error Fix the "
        "file's permissions, then start Toxen again. Toxen stops here so it "
        "doesn't overwrite your settings.",
        cause: error,
      );
    }

    final defaults = <String, Object?>{
      SettingKeys.libraryDirectory.name: ?defaultLibraryDirectory,
    };
    final Map<String, Object?> loaded;
    if (text == null) {
      _isFirstRun = true;
      loaded = defaults;
    } else {
      _isFirstRun = false;
      final parsed = _parseObject(text);
      if (parsed == null) await _keepCorruptCopy(appData);
      loaded = parsed ?? defaults;
    }

    _saveTimer?.cancel();
    _appData = appData;
    _data
      ..clear()
      ..addAll(loaded);
    final applied = migrateSettings(_data, isDesktop: !kIsWeb);
    _isLoaded = true;
    _signal.notify();

    if (applied.isNotEmpty) await _saveAfterMigration();
  }

  static Map<String, Object?>? _parseObject(String text) {
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static Future<void> _keepCorruptCopy(FolderAccess appData) async {
    try {
      await appData.copy(fileName, "$fileName.corrupt");
    } catch (error) {
      throw SettingsException(
        "$fileName in ${appData.path} isn't valid JSON, and Toxen couldn't "
        "keep a copy of it as $fileName.corrupt: $error Fix the folder's "
        "permissions or repair the file, then start Toxen again.",
        cause: error,
      );
    }
  }

  static Future<void> _saveAfterMigration() async {
    try {
      await save();
    } on SettingsException catch (error) {
      events._saveFailed.add(error.message);
    }
  }

  /// The value of [key], or its default when missing or of the wrong type.
  static T get<T>(SettingKey<T> key) => key.read(_data[key.name]);

  /// The stored value of [key] as is, or `null`. Used by
  /// [SettingsResolver] and for keys without a [SettingKey].
  static Object? raw(String key) => _data[key];

  /// The stored value of [key], or its [SettingKey.defaultValue] when the key
  /// is missing. Toxen3 applies defaults to missing keys only, so a stored
  /// `null` stays `null`. This is the global level of [SettingsResolver].
  static Object? valueOrDefault(String key) {
    if (_data.containsKey(key)) return _data[key];
    return _keysByName[key]?.defaultValue;
  }

  /// Sets [key] to [value], notifies and emits on [SettingsEvents.changed].
  /// Doesn't save; call [save] or [scheduleSave].
  static void set<T>(SettingKey<T> key, T value) {
    final Object? stored = value is double ? jsonNumber(value) : value;
    setRaw(key.name, stored);
  }

  /// Sets a raw key, like [set].
  static void setRaw(String key, Object? value) {
    _data[key] = value;
    _signal.notify();
    events._changed.add(key);
  }

  /// Replaces every setting with [values], as an import does. Notifies once
  /// and emits [SettingsEvents.changed] for every key that differs.
  static void replaceAll(Map<String, Object?> values) {
    final changedKeys = <String>{
      for (final entry in values.entries)
        if (!_data.containsKey(entry.key) ||
            !_jsonEquals(_data[entry.key], entry.value))
          entry.key,
      for (final key in _data.keys)
        if (!values.containsKey(key)) key,
    };
    final replacement = Map<String, Object?>.of(values);
    _data
      ..clear()
      ..addAll(replacement);
    _signal.notify();
    changedKeys.forEach(events._changed.add);
  }

  /// Writes `settings.json` atomically (2-space JSON, Toxen3's format plus
  /// `toxen4.formatVersion`). Throws a [SettingsException] when it can't be
  /// written.
  static Future<void> save() async {
    final appData = _appData;
    if (appData == null) {
      throw const SettingsException(
        "Settings can't be saved before they are loaded.",
      );
    }
    _saveTimer?.cancel();
    try {
      await appData.writeText(fileName, toJsonString());
    } catch (error) {
      throw SettingsException(
        "Toxen couldn't save $fileName in ${appData.path}: $error Check that "
        "the folder is writable and the disk isn't full.",
        cause: error,
      );
    }
  }

  /// Saves after [saveDelay] without further changes. For sliders.
  static void scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, () => unawaited(_saveScheduled()));
  }

  static Future<void> _saveScheduled() async {
    try {
      await save();
    } on SettingsException catch (error) {
      events._saveFailed.add(error.message);
    }
  }

  /// The settings as `settings.json` text.
  static String toJsonString() {
    final json = Map<String, Object?>.of(_data);
    final existing = json["toxen4"];
    json["toxen4"] = {
      if (existing is Map<String, Object?>) ...existing,
      "formatVersion": formatVersion,
    };
    return const JsonEncoder.withIndent("  ").convert(json);
  }

  static bool _jsonEquals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_jsonEquals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_jsonEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

/// The [Listenable] of [Settings.listenableFor]. It listens to the settings
/// only while it has listeners of its own.
final class _KeyedListenable implements Listenable {
  _KeyedListenable(this._names);

  final List<String> _names;
  final _listeners = <VoidCallback>[];
  List<Object?> _snapshot = const [];

  List<Object?> _read() => [for (final name in _names) Settings.raw(name)];

  @override
  void addListener(VoidCallback listener) {
    if (_listeners.isEmpty) {
      _snapshot = _read();
      Settings.listenable.addListener(_onSettingsChanged);
    }
    _listeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    if (!_listeners.remove(listener)) return;
    if (_listeners.isEmpty) {
      Settings.listenable.removeListener(_onSettingsChanged);
    }
  }

  void _onSettingsChanged() {
    final current = _read();
    var isChanged = false;
    for (var i = 0; i < current.length; i++) {
      if (!Settings._jsonEquals(current[i], _snapshot[i])) isChanged = true;
    }
    if (!isChanged) return;
    _snapshot = current;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }
}

/// Typed events of [Settings].
final class SettingsEvents {
  SettingsEvents._();

  // Setting changed
  final _changed = StreamController<String>.broadcast();

  /// The name of a key that changed. Listeners that apply settings (volume,
  /// effects, crossfade) filter by name.
  Stream<String> get changed => _changed.stream;

  // Save failed
  final _saveFailed = StreamController<String>.broadcast();

  /// A scheduled save failed, with a message for the user.
  Stream<String> get saveFailed => _saveFailed.stream;
}
