import "dart:typed_data";

import "package:http/http.dart" as http;

import "../../media_formats.dart";
import "../../server/account.dart";
import "../../server/server_config.dart";
import "../../settings.dart";
import "../../song.dart";
import "../../song_library.dart";
import "../../storage/song_info_builder.dart";
import "../../storage/song_storage.dart";
import "../../toxen_exception.dart";
import "provider.dart";
import "provider_proxy.dart";
import "soundcloud_provider.dart";

/// Adds [song], saved in [storage], to the loaded library and returns the
/// library's copy of it.
typedef ProviderSongRegistrar = Future<Song> Function(
  Song song,
  SongStorage storage,
);

/// The providers Toxen can use, and the songs made from their search
/// results (`PRV-01`, `PRV-02`).
///
/// A provider song has no media file: its `provider` reference in
/// `info.json` is resolved to a stream URL every time it plays, as in
/// Toxen3. [instance] is the app's manager; tests build their own with fakes.
class ProviderManager {
  /// Creates a manager of [providers].
  ///
  /// [client] downloads artwork. The other parameters are the app's by
  /// default: the loaded library's storage, the account and the library
  /// reload that registers a new song.
  ProviderManager({
    required List<Provider> providers,
    required this._client,
    SongStorage? Function()? readStorage,
    Set<String> Function()? readUids,
    bool Function()? isLoggedIn,
    ProviderSongRegistrar? register,
  }) : _providers = {for (final provider in providers) provider.id: provider},
       _readStorage = readStorage ?? (() => SongLibrary.storage),
       _readUids =
           readUids ?? (() => {for (final song in SongLibrary.songs) song.uid}),
       _isLoggedIn = isLoggedIn ?? (() => Account.isLoggedIn),
       _register = register ?? _reloadLibrary;

  /// The app's manager with every built-in provider, created on first use.
  static final ProviderManager instance = _create();

  /// The file name an artwork download is stored under, plus its extension.
  static const artworkName = "provider-artwork";

  final Map<String, Provider> _providers;
  final http.Client _client;
  final SongStorage? Function() _readStorage;
  final Set<String> Function() _readUids;
  final bool Function() _isLoggedIn;
  final ProviderSongRegistrar _register;

  static ProviderManager _create() {
    final client = http.Client();
    final proxy = ProviderProxy(
      readServer: () =>
          ServerConfig.resolve(Settings.get(SettingKeys.remoteServer)),
      readToken: () => Account.token,
      client: client,
    );
    return ProviderManager(
      providers: [SoundcloudProvider(client: client, proxy: proxy)],
      client: client,
    );
  }

  /// There is no hook for adding one song, so the library is read again
  /// from its storage.
  static Future<Song> _reloadLibrary(Song song, SongStorage storage) async {
    await SongLibrary.load(storage);
    return SongLibrary.getSong(song.uid) ?? song;
  }

  /// The provider with [id], or `null`.
  Provider? get(String id) => _providers[id];

  /// Every provider, in registration order.
  List<Provider> get all => List.unmodifiable(_providers.values);

  /// Whether [song] streams from a provider.
  bool isProviderSong(Song song) => song.provider?["id"] != null;

  /// Resolves the stream of the provider song [song] (`PB-25`). Throws a
  /// [ToxenException] when the provider is unknown, switched off, or can't
  /// find the track.
  Future<ProviderAudioSource> getAudioSource(Song song) async {
    final reference = song.provider;
    final provider = get("${reference?["id"] ?? ""}");
    if (reference == null || provider == null) {
      throw ToxenException(
        "Unknown song provider: ${reference?["id"] ?? "<missing>"}.",
      );
    }
    if (!provider.isEnabled()) {
      throw ToxenException("${provider.displayName} integration is disabled.");
    }
    return provider.getAudioSource(reference);
  }

  /// Adds the search [result] of [providerId] to the library as a song
  /// without media (`PRV-02`): a folder named "Artist - Title", its artwork
  /// saved as the background, and the provider reference in `info.json`.
  ///
  /// Throws a [ToxenException] when the provider is unknown or off, the
  /// library isn't loaded, or the remote library needs a login. Nothing is
  /// left behind when it fails.
  Future<Song> addSongFromSearchResult(
    String providerId,
    ProviderSearchResult result,
  ) async {
    final provider = get(providerId);
    if (provider == null) {
      throw ToxenException("Unknown provider: $providerId.");
    }
    if (!provider.isEnabled()) {
      throw ToxenException("${provider.displayName} integration is disabled.");
    }
    final storage = _readStorage();
    if (storage == null) {
      throw const ToxenException(
        "The library hasn't loaded yet, so nothing can be added.",
      );
    }
    if (storage.kind == SongStorageKind.cloud && !_isLoggedIn()) {
      throw const ToxenException(
        "Log in before adding provider songs to the remote library.",
      );
    }

    final data = await provider.getInitialSongData(result);
    final folderName = await storage.createSongFolder(
      sanitizeFileName(
        "${result.artist == null ? "" : "${result.artist} - "}${result.title}",
      ),
    );
    final song =
        Song(
            uid: Song.generateUid(taken: _readUids()),
            paths: SongPaths(dirname: folderName),
          )
          ..storage = storage
          ..title = data.title
          ..artist = data.artist
          ..album = data.album
          ..source = data.source
          ..url = data.url
          ..duration = data.duration
          ..provider = data.reference;

    try {
      await _saveArtwork(song, storage, result.artworkUrl);
      await storage.saveInfo(song);
      return await _register(song, storage);
    } catch (_) {
      await storage.deleteSong(song).catchError((Object _) {});
      rethrow;
    }
  }

  /// Downloads [artworkUrl] as the song's background. A failure only costs
  /// the artwork, as in Toxen3.
  Future<void> _saveArtwork(
    Song song,
    SongStorage storage,
    String? artworkUrl,
  ) async {
    if (artworkUrl == null || artworkUrl.isEmpty) return;
    try {
      final response = await _client.get(Uri.parse(artworkUrl));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      final extension = _artworkExtension(artworkUrl);
      final name = "$artworkName$extension";
      await storage.writeFile(
        song,
        name,
        SongWriteData.bytes(Uint8List.fromList(response.bodyBytes)),
      );
      song.paths.background = name;
    } on Exception {
      // The song works without a background.
    }
  }

  static String _artworkExtension(String artworkUrl) {
    final extension = extensionOf(Uri.tryParse(artworkUrl)?.path ?? "");
    return imageExtensions.contains(extension) && extension != ".webm"
        ? extension
        : ".jpg";
  }
}
