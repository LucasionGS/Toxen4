import "../../settings.dart";
import "../../toxen_exception.dart";

/// A track found by [Provider.search] (Toxen3 `ProviderSearchResult`).
final class ProviderSearchResult {
  /// Creates a result.
  const ProviderSearchResult({
    required this.providerId,
    required this.trackId,
    required this.title,
    this.artist,
    this.album,
    this.url,
    this.artworkUrl,
    this.duration,
  });

  /// The [Provider.id] that found it.
  final String providerId;

  /// The provider's own id for the track.
  final String trackId;

  /// The track's title.
  final String title;

  /// The artist, when the provider names one.
  final String? artist;

  /// The album, when the provider names one.
  final String? album;

  /// The track's page on the provider.
  final String? url;

  /// A cover image URL. On web this is a Toxen server URL.
  final String? artworkUrl;

  /// The track's length.
  final Duration? duration;
}

/// Where a provider song's audio can be loaded from (`PB-25`).
final class ProviderAudioSource {
  /// Creates a source for [url].
  const ProviderAudioSource(this.url, {this.crossOriginAnonymous = true});

  /// The stream URL. It may expire, so resolve it again for every play.
  final String url;

  /// Whether the browser must load [url] in CORS mode, which the audio
  /// analyser needs on web.
  final bool crossOriginAnonymous;
}

/// A setting a provider asks for in the Integrations tab.
final class ProviderConfigurationField {
  /// Creates a field stored in the provider's options under [key].
  const ProviderConfigurationField({
    required this.key,
    required this.label,
    this.placeholder,
    this.description,
    this.isPassword = false,
  });

  /// The option key.
  final String key;

  /// The label above the input.
  final String label;

  /// Text shown while the input is empty.
  final String? placeholder;

  /// A help line under the input.
  final String? description;

  /// Whether the input hides what is typed.
  final bool isPassword;
}

/// What a provider fills into a new song before it is saved.
final class ProviderSongData {
  /// Creates the data.
  const ProviderSongData({
    required this.title,
    required this.source,
    required this.reference,
    this.artist,
    this.album,
    this.url,
    this.duration,
  });

  /// The song's title.
  final String title;

  /// The song's artist.
  final String? artist;

  /// The song's album.
  final String? album;

  /// The song's `source`, the provider's display name.
  final String source;

  /// The song's `url`, the track's page.
  final String? url;

  /// The song's length.
  final Duration? duration;

  /// The song's `provider` reference in `info.json`.
  final Map<String, Object?> reference;
}

/// A streaming service Toxen can search and play from (`PRV-01`).
///
/// Settings live in `settings.providers[id]` as `{enabled, auth, options}`,
/// shared with Toxen3. Toxen3 marks providers as experimental.
abstract class Provider {
  /// Creates a provider. [persist] saves `settings.json` after a change,
  /// `Settings.save` unless a test replaces it.
  Provider({Future<void> Function()? persist})
    : _persist = persist ?? Settings.save;

  final Future<void> Function() _persist;

  /// The id used in `settings.providers` and in a song's `provider.id`.
  String get id;

  /// The name shown in the UI and written to a song's `source`.
  String get displayName;

  /// One line saying what the provider does, or `null`.
  String? get description => null;

  /// Whether the provider needs [authenticate] before it can be enabled.
  bool get requiresAuthentication => false;

  /// Whether [search] works at the moment.
  bool canSearch() => true;

  /// The inputs the Integrations tab shows for this provider.
  List<ProviderConfigurationField> getConfigurationFields() => const [];

  /// Searches the provider for [query]. Throws a [ToxenException] with a
  /// message the user can act on.
  Future<List<ProviderSearchResult>> search(String query);

  /// Resolves a playable source for the provider song [reference] (the
  /// song's `provider` map). Throws a [ToxenException] when it can't.
  Future<ProviderAudioSource> getAudioSource(Map<String, Object?> reference);

  /// The song fields for a new song made from [result].
  Future<ProviderSongData> getInitialSongData(
    ProviderSearchResult result,
  ) async {
    final duration = result.duration;
    return ProviderSongData(
      title: result.title,
      artist: result.artist,
      album: result.album,
      source: displayName,
      url: result.url,
      duration: duration,
      reference: {
        "id": id,
        "trackId": result.trackId,
        "url": result.url,
        "title": result.title,
        "artist": result.artist,
        "artworkUrl": result.artworkUrl,
        "duration": duration?.inMilliseconds,
      },
    );
  }

  /// This provider's stored settings, never `null`.
  Map<String, Object?> getSettings() {
    final own = Settings.get(SettingKeys.providers)[id];
    return own is Map<String, Object?> ? own : const {};
  }

  /// Merges [enabled], [auth] and [options] into the stored settings and
  /// saves them. [auth] `null` keeps the stored value; use
  /// [clearAuthentication] to remove it.
  Future<void> saveSettings({
    bool? enabled,
    Map<String, Object?>? auth,
    Map<String, Object?>? options,
  }) async {
    final current = getSettings();
    final currentOptions = current["options"];
    final next = <String, Object?>{
      ...current,
      "enabled": ?enabled,
      "auth": ?auth,
      if (options != null)
        "options": {
          if (currentOptions is Map<String, Object?>) ...currentOptions,
          ...options,
        },
    };
    Settings.set(SettingKeys.providers, {
      ...Settings.get(SettingKeys.providers),
      id: next,
    });
    await _persist();
  }

  /// Whether the user switched the provider on.
  bool isEnabled() => getSettings()["enabled"] == true;

  /// Switches the provider on or off. Switching on a provider that
  /// [requiresAuthentication] runs [authenticate] first.
  Future<void> setEnabled(bool enabled) async {
    if (enabled && requiresAuthentication && !isAuthenticated()) {
      await authenticate();
    }
    if (enabled && requiresAuthentication && !isAuthenticated()) {
      throw ToxenException(
        "$displayName requires authentication before it can be enabled.",
      );
    }
    await saveSettings(enabled: enabled);
  }

  /// Whether the provider has what it needs to sign in.
  bool isAuthenticated() =>
      !requiresAuthentication || getSettings()["auth"] != null;

  /// Signs in. Toxen3 defines no flow for any provider, so the default
  /// throws.
  Future<void> authenticate() async {
    throw ToxenException(
      "$displayName does not define an authentication flow yet.",
    );
  }

  /// Removes the stored sign-in.
  Future<void> clearAuthentication() async {
    Settings.set(SettingKeys.providers, {
      ...Settings.get(SettingKeys.providers),
      id: {...getSettings(), "auth": null},
    });
    await _persist();
  }

  /// The stored option [key], or [fallback] when it is missing or not a
  /// string.
  String getOption(String key, [String fallback = ""]) {
    final options = getSettings()["options"];
    final value = options is Map ? options[key] : null;
    return value is String ? value : fallback;
  }

  /// Stores the option [key] and saves.
  Future<void> setOption(String key, Object? value) =>
      saveSettings(options: {key: value});
}
