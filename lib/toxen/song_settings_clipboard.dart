import "dart:convert";

import "json_x.dart";
import "song.dart";
import "song_library.dart";
import "storage/song_file_names.dart";
import "toxen_exception.dart";

/// Which settings a clipboard payload holds.
enum SongSettingsKind {
  /// The overrides of the song itself.
  settings("settings"),

  /// The overrides of the song for one playlist.
  playlistSettings("playlistSettings");

  const SongSettingsKind(this.json);

  /// The value of `__type` in the clipboard JSON.
  final String json;
}

/// Settings read from the clipboard by [SongSettingsClipboard.parse].
final class SongSettingsPayload {
  /// Creates a payload of [kind] with the override keys in [settings].
  const SongSettingsPayload({
    required this.kind,
    required this.settings,
    this.sourceUid,
  });

  /// Whether these are song or playlist overrides.
  final SongSettingsKind kind;

  /// The override keys, as `info.json` keys. `paths` holds only the
  /// background file name.
  final Map<String, Object?> settings;

  /// Uid of the song the settings were copied from, if the clipboard says.
  final String? sourceUid;
}

/// Copies a song's look and effect settings (not its metadata) to the text
/// clipboard as JSON and pastes them onto other songs (Toxen3
/// `SongSettingsClipboard.ts`, `LIB-20`).
///
/// This file only builds and reads the text and applies it to songs; the
/// widgets move the text to and from the system clipboard, because `toxen/`
/// has no access to it. The JSON carries a marker so text copied elsewhere is
/// refused.
abstract final class SongSettingsClipboard {
  /// Key that marks clipboard text as copied Toxen settings.
  static const marker = "__toxenSettingsCopy";

  static const _typeKey = "__type";
  static const _sourceKey = "__sourceUid";

  /// The clipboard text for the overrides of [song].
  static String encodeSettings(Song song) {
    final settings = song.settings.toJson();
    final background = song.paths.background;
    settings["paths"] = background == null ? null : {"background": background};
    return _encode(SongSettingsKind.settings, song.uid, settings);
  }

  /// The clipboard text for the overrides of [song] in the playlist with
  /// [playlistId], or `null` when it has none.
  static String? encodePlaylistSettings(Song song, String playlistId) {
    final overrides = song.playlistSettingsFor(playlistId);
    if (overrides == null || overrides.isEmpty) return null;
    final settings = overrides.toJson();
    final background = overrides.paths?.background;
    settings["paths"] = background == null ? null : {"background": background};
    return _encode(SongSettingsKind.playlistSettings, song.uid, settings);
  }

  static String _encode(
    SongSettingsKind kind,
    String sourceUid,
    Map<String, Object?> settings,
  ) {
    settings.removeWhere((key, value) => value == null);
    return jsonEncode({
      marker: true,
      _typeKey: kind.json,
      _sourceKey: sourceUid,
      ...settings,
    });
  }

  /// Reads clipboard [text] as copied settings of [kind].
  ///
  /// Throws a [ToxenException] whose message says what to copy instead when
  /// [text] is empty, isn't JSON, or isn't settings of [kind].
  static SongSettingsPayload parse(String? text, SongSettingsKind kind) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text ?? "");
    } on FormatException {
      throw const ToxenException(
        "The clipboard doesn't hold copied settings. Use \"Copy settings\" "
        "on a song first.",
      );
    }
    if (decoded is! Map<String, Object?> ||
        decoded[marker] != true ||
        decoded[_typeKey] != kind.json) {
      throw ToxenException(
        kind == SongSettingsKind.settings
            ? "The clipboard doesn't hold copied song settings. Use \"Copy "
                  "settings\" on a song first."
            : "The clipboard doesn't hold copied playlist settings. Use "
                  "\"Copy playlist settings\" on a song first.",
      );
    }
    final settings = {
      for (final entry in decoded.entries)
        if (entry.key != marker &&
            entry.key != _typeKey &&
            entry.key != _sourceKey)
          entry.key: entry.value,
    };
    return SongSettingsPayload(
      kind: kind,
      settings: settings,
      sourceUid: decoded.string(_sourceKey),
    );
  }

  /// Applies [payload] to each of [targets] and saves them, returning how
  /// many were changed.
  ///
  /// Keys in the payload replace the target's value; keys it doesn't have
  /// are kept. For [SongSettingsKind.playlistSettings] the overrides go to
  /// the playlist with [playlistId], which is required then. When the
  /// settings came from another song, its background image and the images
  /// named by style options that [isSongImageOption] accepts are copied into
  /// the target's folder, and references whose copy failed are dropped.
  /// [lookupSong] finds the source song by uid.
  ///
  /// Throws a [SongStorageException] when the library is read-only, and
  /// stops at the first song that can't be saved.
  static Future<int> paste(
    SongSettingsPayload payload,
    List<Song> targets, {
    String? playlistId,
    required Song? Function(String uid) lookupSong,
    required bool Function(String styleId, String optionKey) isSongImageOption,
  }) async {
    if (SongLibrary.isReadOnly) {
      throw const SongStorageException(
        "The library is open read-only until the Toxen3 import is done or "
        "skipped, so settings can't be pasted yet. Import from Toxen3 or skip "
        "the import first.",
      );
    }
    final isPlaylist = payload.kind == SongSettingsKind.playlistSettings;
    if (isPlaylist && playlistId == null) {
      throw ArgumentError("Pasting playlist settings needs a playlist id.");
    }
    final uid = payload.sourceUid;
    final source = uid == null ? null : lookupSong(uid);

    for (final target in targets) {
      final settings = {...payload.settings};
      if (source != null && source.uid != target.uid) {
        await _copyImages(source, target, settings, isSongImageOption);
      }
      final background = _background(settings);
      settings.remove("paths");

      if (isPlaylist) {
        final existing = target.playlistSettings[playlistId];
        final merged = {...?existing?.toJson(), ...settings};
        if (background != null) merged["paths"] = {"background": background};
        target.playlistSettings[playlistId!] = SongSettings.fromJson(
          merged,
          isPlaylistLevel: true,
        );
      } else {
        target.settings = SongSettings.fromJson({
          ...target.settings.toJson(),
          ...settings,
        });
        if (background != null) target.paths.background = background;
      }
      await SongLibrary.saveSong(target);
    }
    return targets.length;
  }

  static String? _background(Map<String, Object?> settings) {
    final paths = settings["paths"];
    return paths is Map<String, Object?>
        ? paths.nonEmptyString("background")
        : null;
  }

  /// Copies the background and song-image options of [source] into
  /// [target]'s folder and removes the references to files that didn't copy.
  /// A copy that had to take another name (the target already has a
  /// different file of that name) is referenced by that name.
  static Future<void> _copyImages(
    Song source,
    Song target,
    Map<String, Object?> settings,
    bool Function(String styleId, String optionKey) isSongImageOption,
  ) async {
    final paths = settings["paths"];
    if (paths is Map<String, Object?>) {
      final background = paths.nonEmptyString("background");
      if (background != null) {
        final copied = await _copyFile(source, target, background);
        if (copied == null) {
          settings.remove("paths");
        } else {
          settings["paths"] = {...paths, "background": copied};
        }
      }
    }

    final options = settings["visualizerStyleOptions"];
    if (options is! Map<String, Object?>) return;
    final kept = <String, Object?>{};
    for (final style in options.entries) {
      final values = style.value;
      if (values is! Map<String, Object?>) continue;
      final styleKept = <String, Object?>{};
      for (final option in values.entries) {
        final file = option.value;
        if (isSongImageOption(style.key, option.key) &&
            file is String &&
            file.isNotEmpty) {
          final copied = await _copyFile(source, target, file);
          if (copied != null) styleKept[option.key] = copied;
          continue;
        }
        styleKept[option.key] = option.value;
      }
      if (styleKept.isNotEmpty) kept[style.key] = styleKept;
    }
    if (kept.isEmpty) {
      settings.remove("visualizerStyleOptions");
    } else {
      settings["visualizerStyleOptions"] = kept;
    }
  }

  /// Copies [relPath] of [source] into [target]'s folder and returns its
  /// name there, or null when it couldn't be copied.
  static Future<String?> _copyFile(
    Song source,
    Song target,
    String relPath,
  ) async {
    final from = source.storage;
    final to = target.storage;
    if (from == null || to == null) return null;
    try {
      final bytes = await from.readBytes(source, relPath);
      if (bytes == null) return null;
      return await SongFileNames.writeBytes(to, target, relPath, bytes);
    } on ToxenException {
      return null;
    }
  }
}
