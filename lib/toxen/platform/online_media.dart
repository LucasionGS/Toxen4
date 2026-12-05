import "picked_file.dart";

/// A video or track that yt-dlp found (`YTD-03`): Toxen3's `VideoInfo`.
final class OnlineVideo {
  /// Creates a video description.
  const OnlineVideo({
    required this.title,
    required this.originalUrl,
    this.thumbnail = "",
    this.uploader = "",
    this.artist,
    this.track,
    this.creator,
    this.playlistTitle,
    this.subtitles = const {},
    this.automaticCaptions = const {},
  });

  /// Reads one `--dump-json` entry, as Toxen3 did: empty strings for missing
  /// text, the last thumbnail when there is a list of them, and the page URL
  /// when there is no direct one. [json] must be a JSON object.
  factory OnlineVideo.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key] is String ? json[key] as String : "";
    String? optional(String key) {
      final value = text(key);
      return value.isEmpty ? null : value;
    }

    var thumbnail = text("thumbnail");
    if (thumbnail.isEmpty && json["thumbnails"] is List) {
      final thumbnails = json["thumbnails"] as List;
      if (thumbnails.isNotEmpty && thumbnails.last is Map) {
        final url = (thumbnails.last as Map)["url"];
        if (url is String) thumbnail = url;
      }
    }
    Set<String> languages(String key) {
      final value = json[key];
      return value is Map ? value.keys.whereType<String>().toSet() : const {};
    }

    final url = [
      text("url"),
      text("original_url"),
      text("webpage_url"),
    ].firstWhere((url) => url.isNotEmpty, orElse: () => "");
    return OnlineVideo(
      title: text("title"),
      originalUrl: url,
      thumbnail: thumbnail,
      uploader: text("uploader").isNotEmpty
          ? text("uploader")
          : text("channel"),
      artist: optional("artist") ?? optional("creator"),
      track: optional("track"),
      creator: optional("creator"),
      playlistTitle: optional("playlist_title") ?? optional("playlist"),
      subtitles: languages("subtitles"),
      automaticCaptions: languages("automatic_captions"),
    );
  }

  /// The video's title.
  final String title;

  /// The page the video lives on; what yt-dlp downloads.
  final String originalUrl;

  /// A thumbnail URL, or an empty string.
  final String thumbnail;

  /// The channel or account that uploaded it.
  final String uploader;

  /// The artist, when the site knows it.
  final String? artist;

  /// The track name, when the site knows it.
  final String? track;

  /// The creator, when the site knows it.
  final String? creator;

  /// The playlist the entry came from, for a playlist listing.
  final String? playlistTitle;

  /// Language codes of the uploaded subtitles.
  final Set<String> subtitles;

  /// Language codes of the automatic captions.
  final Set<String> automaticCaptions;

  /// The languages a subtitle can be downloaded in, by name. A language with
  /// uploaded subtitles is not listed again for its automatic captions.
  List<SubtitleLanguage> get subtitleLanguages {
    final languages = [
      for (final code in subtitles)
        SubtitleLanguage(code, languageName(code), isAutomatic: false),
      for (final code in automaticCaptions)
        if (!subtitles.contains(code))
          SubtitleLanguage(code, languageName(code), isAutomatic: true),
    ];
    languages.sort((a, b) => a.name.compareTo(b.name));
    return languages;
  }

  /// The language names Toxen3 knew; other codes show in upper case.
  static const _languageNames = {
    "en": "English",
    "es": "Spanish",
    "fr": "French",
    "de": "German",
    "it": "Italian",
    "pt": "Portuguese",
    "ru": "Russian",
    "ja": "Japanese",
    "ko": "Korean",
    "zh": "Chinese",
    "ar": "Arabic",
    "hi": "Hindi",
    "nl": "Dutch",
    "sv": "Swedish",
    "no": "Norwegian",
    "da": "Danish",
    "fi": "Finnish",
    "pl": "Polish",
    "tr": "Turkish",
    "th": "Thai",
    "vi": "Vietnamese",
    "cs": "Czech",
    "hu": "Hungarian",
    "el": "Greek",
    "he": "Hebrew",
    "uk": "Ukrainian",
    "bg": "Bulgarian",
    "hr": "Croatian",
    "ro": "Romanian",
    "sk": "Slovak",
    "sl": "Slovenian",
    "et": "Estonian",
    "lv": "Latvian",
    "lt": "Lithuanian",
    "mt": "Maltese",
  };

  /// The English name of the language [code], or [code] in upper case.
  static String languageName(String code) =>
      _languageNames[code] ?? code.toUpperCase();

  /// Whether [url] is a YouTube link with a playlist (`list=`), which Toxen3
  /// lists as a playlist instead of a single video.
  static bool isPlaylistUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasAuthority) return false;
    final host = uri.host;
    return (host.contains("youtube.com") || host.contains("youtu.be")) &&
        uri.queryParameters.containsKey("list");
  }
}

/// A subtitle language of an [OnlineVideo].
final class SubtitleLanguage {
  /// Creates a language entry.
  const SubtitleLanguage(this.code, this.name, {required this.isAutomatic});

  /// The language code yt-dlp takes, such as `en`.
  final String code;

  /// The English name of the language.
  final String name;

  /// Whether this is an automatic caption instead of uploaded subtitles.
  final bool isAutomatic;

  /// The label for a dropdown, such as `English (Manual)`.
  String get label => "$name (${isAutomatic ? "Auto" : "Manual"})";
}

/// Audio that yt-dlp downloaded into a temp folder, waiting to be imported.
final class DownloadedMedia {
  /// Creates a download result. [discard] deletes the temp files.
  const DownloadedMedia({
    required this.audioPath,
    required this.audioName,
    required this.audioFile,
    required this.discard,
    this.subtitleName,
    this.subtitleText,
  });

  /// The downloaded MP3.
  final String audioPath;

  /// The file name the song should be imported under.
  final String audioName;

  /// The downloaded MP3 as a file to import, named [audioName].
  final PickedFile audioFile;

  /// The subtitle file's name with its extension, when one was downloaded.
  final String? subtitleName;

  /// The subtitle file's text, when one was downloaded.
  final String? subtitleText;

  /// Deletes the downloaded files. Call it once the song is imported.
  final Future<void> Function() discard;
}
