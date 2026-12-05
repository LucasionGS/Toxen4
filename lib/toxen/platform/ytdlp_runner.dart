import "dart:async";
import "dart:convert";
import "dart:ffi" show Abi;
import "dart:io";
import "dart:math" as math;
import "dart:typed_data";

import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "media_tools.dart";
import "picked_file.dart";
import "tool_process.dart";

/// Downloads [url] to [destination], reporting the fraction done.
typedef FileDownloader = Future<void> Function(
  Uri url,
  String destination,
  void Function(double fraction)? onProgress,
);

/// Downloads with a [HttpClient], following redirects, which GitHub's
/// "latest release" links use.
Future<void> downloadFile(
  Uri url,
  String destination,
  void Function(double fraction)? onProgress,
) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = "Toxen";
  try {
    final request = await client.getUrl(url);
    final response = await request.close();
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw HttpException("HTTP ${response.statusCode}", uri: url);
    }
    final length = response.contentLength;
    var received = 0;
    final sink = File(destination).openWrite();
    try {
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (length > 0) onProgress?.call((received / length).clamp(0.0, 1.0));
      }
    } finally {
      await sink.close();
    }
  } finally {
    client.close();
  }
}

/// Reads the tag of the newest yt-dlp release, such as `2025.10.22`.
typedef LatestVersionFetcher = Future<String> Function();

/// Asks GitHub for the tag of yt-dlp's latest release (Toxen3 read it with
/// `YTDlpWrap.getGithubReleases`).
Future<String> fetchLatestYtdlpVersion() async {
  final url = Uri.parse(
    "https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest",
  );
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = "Toxen";
  try {
    final request = await client.getUrl(url);
    request.headers.set(
      HttpHeaders.acceptHeader,
      "application/vnd.github+json",
    );
    final response = await request.close().timeout(const Duration(seconds: 30));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException("HTTP ${response.statusCode}", uri: url);
    }
    final json = jsonDecode(body);
    final tag = json is Map<String, Object?> ? json["tag_name"] : null;
    if (tag is! String || tag.trim().isEmpty) {
      throw const FormatException("The release has no tag_name.");
    }
    return tag.trim();
  } finally {
    client.close();
  }
}

/// Runs yt-dlp: finds or installs it, lists what a link holds, and downloads
/// audio and subtitles (`YTD-01`, `YTD-03` to `YTD-06`). Used by
/// `ProcessMediaTools`.
final class YtdlpRunner {
  /// Creates the runner. Downloads go into [tempFolder]; an installed yt-dlp
  /// lives in [toolsFolder]. [ffmpegPath] says where ffmpeg is, when it isn't
  /// on the `PATH`.
  YtdlpRunner({
    required this.tempFolder,
    required this.toolsFolder,
    required this.startProcess,
    required this.lookUp,
    required this.ffmpegPath,
    this.download = downloadFile,
    this.fetchLatestVersion = fetchLatestYtdlpVersion,
  });

  /// Folder for downloads in progress.
  final String tempFolder;

  /// The app's own tools folder.
  final String toolsFolder;

  /// Runs yt-dlp.
  final ProcessStarter startProcess;

  /// Looks for programs on the `PATH`.
  final PathLookup lookUp;

  /// The ffmpeg path, or `null`, read when a download starts.
  final String? Function() ffmpegPath;

  /// Downloads the yt-dlp binary.
  final FileDownloader download;

  /// Reads the latest release's tag, for [checkUpdate].
  final LatestVersionFetcher fetchLatestVersion;

  String? _path;

  // Example: `[download]  45.3% of   3.52MiB at  1.23MiB/s ETA 00:02`
  // Example: `[download] 100% of    3.52MiB in 00:00:03 at 1.10MiB/s`
  static final _progressPattern = RegExp(r"\[download\]\s+(\d+(?:\.\d+)?)%");

  /// Subtitle formats Toxen reads.
  static const _subtitleExtensions = [".srt", ".vtt"];

  /// Whether [findYtdlp] has found yt-dlp.
  bool get isFound => _path != null;

  static String get _binaryName => Platform.isWindows ? "yt-dlp.exe" : "yt-dlp";

  /// The release asset to download for this platform.
  static String get _releaseAsset {
    if (Platform.isWindows) return "yt-dlp.exe";
    if (Platform.isMacOS) return "yt-dlp_macos";
    final isArm = Abi.current() == Abi.linuxArm64;
    return isArm ? "yt-dlp_linux_aarch64" : "yt-dlp_linux";
  }

  /// Looks for yt-dlp on the `PATH`, then in [toolsFolder].
  Future<String?> find() async =>
      _path = await findTool("yt-dlp", toolsFolder, lookUp);

  /// Downloads yt-dlp into [toolsFolder] and returns its path.
  Future<String> install({void Function(double fraction)? onProgress}) async {
    final target = p.join(toolsFolder, _binaryName);
    final temp = "$target.download";
    try {
      await Directory(toolsFolder).create(recursive: true);
      await download(
        Uri.parse(
          "https://github.com/yt-dlp/yt-dlp/releases/latest/download/"
          "$_releaseAsset",
        ),
        temp,
        onProgress,
      );
      if (!Platform.isWindows) {
        final result = await Process.run("chmod", ["755", temp]);
        if (result.exitCode != 0) {
          throw FileSystemException("chmod failed: ${result.stderr}", temp);
        }
      }
      await File(temp).rename(target);
    } on Object catch (error) {
      await _deleteQuietly(temp);
      throw MediaToolsException(
        "Failed to download yt-dlp. Check your internet connection. "
        "${_installHint()}.",
        cause: error,
      );
    }
    return _path = target;
  }

  /// Path of the yt-dlp that [install] puts in [toolsFolder].
  String get managedPath => p.join(toolsFolder, _binaryName);

  /// Updates the yt-dlp in [toolsFolder] when a newer release is out
  /// (`DIST-03`, Toxen3 `checkMediaDownloader`): compares its `--version`
  /// with the latest release and downloads that one when they differ. A
  /// yt-dlp anywhere else, such as the system's, is never touched.
  ///
  /// Returns whether it updated: `false` when Toxen installed none or it is
  /// current. [onUpdating] runs before the download. Throws a
  /// [MediaToolsException] when the check or the download fails.
  Future<bool> checkUpdate({void Function()? onUpdating}) async {
    final managed = managedPath;
    if (!await File(managed).exists()) return false;
    final result = await runTool(
      startProcess,
      managed,
      const ["--version"],
      keepStdout: true,
      timeout: const Duration(seconds: 30),
      missingMessage: _missingMessage,
    );
    final current = result.stdout
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => "");
    if (result.exitCode != 0 || current.isEmpty) {
      throw MediaToolsException(
        _failureMessage("check yt-dlp's version", result),
      );
    }
    final String latest;
    try {
      latest = await fetchLatestVersion();
    } on Object catch (error) {
      throw MediaToolsException(
        "Could not check for a newer yt-dlp. Check your internet connection.",
        cause: error,
      );
    }
    if (latest == current) return false;
    onUpdating?.call();
    // Installing points the runner at the managed copy; keep the one found
    final found = _path;
    try {
      await install();
    } finally {
      _path = found;
    }
    return true;
  }

  String _installHint() => installHint(
    pacman: "yt-dlp",
    apt: "yt-dlp",
    link: "https://github.com/yt-dlp/yt-dlp/releases",
  );

  String get _missingMessage =>
      "yt-dlp wasn't found. Use \"Install yt-dlp\" in the Media Downloader. "
      "${_installHint()}, then try again.";

  String _requirePath() {
    final path = _path;
    if (path == null) throw MediaToolsException(_missingMessage);
    return path;
  }

  /// Reads the JSON lines of `--dump-json` into videos, skipping lines that
  /// aren't JSON objects.
  static List<OnlineVideo> parseVideos(Iterable<String> lines) {
    final videos = <OnlineVideo>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith("{")) continue;
      try {
        final json = jsonDecode(trimmed);
        if (json is Map<String, dynamic>) {
          videos.add(OnlineVideo.fromJson(json));
        }
      } on FormatException {
        // yt-dlp prints warnings between the entries.
      }
    }
    return videos;
  }

  /// See [MediaTools.fetchVideoInfo].
  Future<List<OnlineVideo>> fetchVideoInfo(String url) =>
      _list(url, ["--dump-json", "--no-warnings"]);

  /// See [MediaTools.fetchPlaylist].
  Future<List<OnlineVideo>> fetchPlaylist(String url) => _list(url, [
    "--flat-playlist",
    "--dump-json",
    "--quiet",
    "--no-warnings",
  ]);

  /// Throws unless [url] is an `http://` or `https://` link. yt-dlp would take
  /// anything else, such as `--exec=...`, for an option.
  static void _checkUrl(String url) {
    final scheme = Uri.tryParse(url.trim())?.scheme.toLowerCase();
    if (scheme != "http" && scheme != "https") {
      throw ToxenException(
        "\"$url\" isn't a web link. Use a link that starts with http:// or "
        "https://.",
      );
    }
  }

  Future<List<OnlineVideo>> _list(String url, List<String> options) async {
    _checkUrl(url);
    final result = await runTool(
      startProcess,
      _requirePath(),
      [...options, "--", url.trim()],
      keepStdout: true,
      missingMessage: _missingMessage,
    );
    final videos = parseVideos(result.stdout);
    if (videos.isEmpty && result.exitCode != 0) {
      throw MediaToolsException(_failureMessage("read that link", result));
    }
    return videos;
  }

  String _failureMessage(String doing, ToolResult result) {
    final last = result.tail.isEmpty ? "no output" : result.tail.last;
    if (last.contains("ffmpeg") && last.contains("not found")) {
      return "yt-dlp needs ffmpeg to $doing, and ffmpeg wasn't found. "
          "${installHint(pacman: "ffmpeg", apt: "ffmpeg", link: "https://ffmpeg.org/download.html")}"
          ", then try again.";
    }
    return "yt-dlp could not $doing (exit code ${result.exitCode}: $last). "
        "Check the link, or update yt-dlp.";
  }

  /// See [MediaTools.downloadAudio].
  Future<DownloadedMedia> downloadAudio(
    OnlineVideo video, {
    String? subtitleLanguage,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final ytdlp = _requirePath();
    _checkUrl(video.originalUrl);
    await Directory(tempFolder).create(recursive: true);
    final base = _randomName();
    final audioPath = p.join(tempFolder, "$base.mp3");
    final files = <String>[audioPath];
    Future<void> discard() async {
      for (final file in files) {
        await _deleteQuietly(file);
      }
    }

    try {
      String? subtitlePath;
      if (subtitleLanguage != null) {
        subtitlePath = await _downloadSubtitles(
          ytdlp,
          video,
          base,
          subtitleLanguage,
          cancel,
        );
        if (subtitlePath != null) files.add(subtitlePath);
      }
      final ffmpeg = ffmpegPath();
      final result = await runTool(
        startProcess,
        ytdlp,
        [
          "--no-playlist",
          "--newline",
          "--extract-audio",
          "--audio-format",
          "mp3",
          "--audio-quality",
          "0",
          if (ffmpeg != null) ...["--ffmpeg-location", ffmpeg],
          "--output",
          audioPath,
          "--",
          video.originalUrl.trim(),
        ],
        onStdout: (line) {
          final percent = _progressPattern.firstMatch(line)?.group(1);
          if (percent != null) {
            onProgress?.call((double.parse(percent) / 100).clamp(0.0, 1.0));
          }
        },
        cancel: cancel,
        missingMessage: _missingMessage,
      );
      if (result.exitCode != 0 || !await File(audioPath).exists()) {
        throw MediaToolsException(
          _failureMessage("download ${video.title}", result),
        );
      }
      onProgress?.call(1);
      String? subtitleText;
      String? subtitleName;
      if (subtitlePath != null) {
        subtitleText = await File(subtitlePath).readAsString();
        final name = _fileName(video);
        subtitleName = "$name${p.extension(subtitlePath)}";
      }
      final audioName = "${_fileName(video)}.mp3";
      return DownloadedMedia(
        audioPath: audioPath,
        audioName: audioName,
        audioFile: _DownloadedFile(audioName, audioPath),
        subtitleName: subtitleName,
        subtitleText: subtitleText,
        discard: discard,
      );
    } on Object {
      await discard();
      rethrow;
    }
  }

  /// Downloads the subtitles of [video] into [tempFolder] as `base.*.ext`
  /// and picks the best file. Retries without the language filter when the
  /// first run fails, as Toxen3 did. Returns `null` when none was found.
  Future<String?> _downloadSubtitles(
    String ytdlp,
    OnlineVideo video,
    String base,
    String language,
    ToolCancelToken? cancel,
  ) async {
    final output = p.join(tempFolder, "$base.%(ext)s");
    final common = [
      "--write-subs",
      "--write-auto-subs",
      "--skip-download",
      "--output",
      output,
    ];
    final target = ["--", video.originalUrl.trim()];
    final first = await runTool(
      startProcess,
      ytdlp,
      [...common, "--sub-langs", "$language,-live_chat", ...target],
      cancel: cancel,
      missingMessage: _missingMessage,
    );
    if (first.exitCode != 0) {
      await runTool(
        startProcess,
        ytdlp,
        [...common, ...target],
        cancel: cancel,
        missingMessage: _missingMessage,
      );
    }
    final found = <String>[];
    await for (final entity in Directory(tempFolder).list()) {
      final name = p.basename(entity.path);
      if (entity is File &&
          name.startsWith("$base.") &&
          _subtitleExtensions.contains(p.extension(name))) {
        found.add(entity.path);
      }
    }
    final chosen = pickSubtitle(found, language);
    for (final path in found) {
      if (path != chosen) await _deleteQuietly(path);
    }
    return chosen;
  }

  /// Chooses among downloaded subtitle files: the one with the requested
  /// [language] in its name, else an SRT, else any.
  static String? pickSubtitle(List<String> paths, String language) {
    if (paths.isEmpty) return null;
    final sorted = [...paths]..sort();
    for (final path in sorted) {
      if (p.basename(path).contains(".$language.")) return path;
    }
    for (final path in sorted) {
      if (path.endsWith(".srt")) return path;
    }
    return sorted.first;
  }

  /// `Uploader - Title` with everything but letters and digits turned into
  /// `_`, which the library turns back into spaces (Toxen3 `importAudio`).
  static String _fileName(OnlineVideo video) {
    String clean(String text) =>
        text.replaceAll(RegExp(r"[^\p{L}\p{N}]", unicode: true), "_");
    return "${clean(video.uploader)} - ${clean(video.title)}";
  }

  static String _randomName() {
    final random = math.Random();
    return List.generate(
      8,
      (_) => "abcdefghijklmnopqrstuvwxyz0123456789"[random.nextInt(36)],
    ).join();
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// A downloaded file waiting to be imported under [name].
final class _DownloadedFile implements PickedFile {
  _DownloadedFile(this.name, this.path);

  @override
  final String name;

  @override
  final String path;

  @override
  String get relativePath => name;

  @override
  int? get sizeBytes => File(path).lengthSync();

  @override
  Future<Uint8List> readBytes() => File(path).readAsBytes();
}
