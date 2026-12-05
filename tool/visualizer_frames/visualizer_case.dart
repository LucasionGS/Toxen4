// The cases of `tool/fixtures/visualizer_cases.json`, read the way
// `tool/toxen3_reference/render_styles.ts` reads them, and turned into the
// settings and extras `VisualizerLayer` draws. Shared by
// `visualizer_frames.dart` and `tool/visualizer_bench/`.
import "dart:convert";
import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:toxen/visualizers/particles/rainfall.dart";
import "package:toxen/visualizers/particles/star_rush.dart";
import "package:toxen/visualizers/visualizer_input.dart";
import "package:toxen/visualizers/visualizer_layer.dart";

/// Path of the case file, relative to the repository root.
const visualizerCasesPath = "tool/fixtures/visualizer_cases.json";

/// Path of the logo the "With Logo" styles draw.
const logoPath = "assets/images/toxen.png";

/// The case file: canvas size, the shared spectrum and every case.
final class VisualizerCaseFile {
  VisualizerCaseFile._({
    required this.width,
    required this.height,
    required this.spectrumPath,
    required this.imagesDir,
    required this.cases,
  });

  /// Reads [path] and fills every case in from the file's `defaults`.
  static Future<VisualizerCaseFile> load([
    String path = visualizerCasesPath,
  ]) async {
    return VisualizerCaseFile.fromJson(
      jsonDecode(await File(path).readAsString()),
      path,
    );
  }

  /// Reads the already decoded case file [json]; [path] names it in errors.
  /// The web harness uses this, as it can't read files.
  factory VisualizerCaseFile.fromJson(
    Object? json, [
    String path = visualizerCasesPath,
  ]) {
    if (json is! Map<String, Object?>) {
      throw FormatException("$path is not a JSON object.");
    }
    final defaults = _map(json["defaults"], "defaults");
    final entries = json["cases"];
    if (entries is! List<Object?>) {
      throw FormatException("$path has no `cases` array.");
    }
    return VisualizerCaseFile._(
      width: _int(json["width"], "width"),
      height: _int(json["height"], "height"),
      spectrumPath: _string(json["spectrum"], "spectrum"),
      imagesDir: _string(json["images"], "images"),
      cases: [
        for (final entry in entries)
          VisualizerCase._({...defaults, ..._map(entry, "case")}),
      ],
    );
  }

  /// Canvas width in pixels.
  final int width;

  /// Canvas height in pixels.
  final int height;

  /// The JSON file with the shared `spectrum` array.
  final String spectrumPath;

  /// Folder that image names in cases are relative to.
  final String imagesDir;

  /// Every case, in file order.
  final List<VisualizerCase> cases;

  /// The cases whose style or id is in [names], all of them when [names] is
  /// null. Throws an [ArgumentError] for a name that matches nothing.
  List<VisualizerCase> select(List<String>? names) {
    if (names == null) return cases;
    final unknown = names.where(
      (name) => !cases.any((entry) => entry.id == name || entry.style == name),
    );
    if (unknown.isNotEmpty) {
      throw ArgumentError(
        "No case or style named ${unknown.join(", ")} in "
        "$visualizerCasesPath.",
      );
    }
    return [
      for (final entry in cases)
        if (names.contains(entry.id) || names.contains(entry.style)) entry,
    ];
  }

  /// Reads the shared spectrum.
  Future<Uint8List> loadSpectrum() async {
    final json = jsonDecode(await File(spectrumPath).readAsString());
    final values = _map(json, spectrumPath)["spectrum"];
    if (values is! List<Object?>) {
      throw FormatException("$spectrumPath has no `spectrum` array.");
    }
    return Uint8List.fromList([
      for (final value in values) (value! as num).toInt(),
    ]);
  }

  /// Decodes the logo and every image the [cases] name, by name.
  Future<CaseImages> loadImages(Iterable<VisualizerCase> cases) async {
    final images = <String, ui.Image>{};
    for (final entry in cases) {
      for (final name in entry.imageNames) {
        images[name] ??= await _decode("$imagesDir/$name");
      }
    }
    return CaseImages(logo: await _decode(logoPath), byName: images);
  }

  static Future<ui.Image> _decode(String path) async {
    final file = File(path);
    if (!file.existsSync()) throw FileSystemException("Image not found", path);
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}

/// The decoded images of a run.
final class CaseImages {
  /// Creates the set.
  const CaseImages({required this.logo, required this.byName});

  /// The Toxen logo.
  final ui.Image logo;

  /// Images named by cases (`songImage` options, the Rainfall image).
  final Map<String, ui.Image> byName;
}

/// One case with its defaults filled in.
final class VisualizerCase {
  VisualizerCase._(this._json);

  final Map<String, Object?> _json;

  /// Unique id, the file name of its renders.
  String get id => _string(_json["id"], "id");

  /// Style id.
  String get style => _string(_json["style"], "style");

  /// Animation clock of the kept frame in milliseconds.
  double get time => _double(_json["time"], "time");

  /// Song position in seconds.
  double get songTime => _double(_json["songTime"], "songTime");

  /// Whether playback is paused (no particles).
  bool get isPaused => _json["isPaused"] == true;

  /// Mulberry32 seed of the particles.
  int get seed => _int(_json["seed"], "seed");

  /// Frames drawn before the kept one.
  int get warmupFrames => _int(_json["warmupFrames"], "warmupFrames");

  /// Time between frames in milliseconds.
  double get frameMs => _double(_json["frameMs"], "frameMs");

  /// The fixed `dynLight`, or null to compute it from the spectrum.
  double? get dynLight => (_json["dynLight"] as num?)?.toDouble();

  /// Style options.
  Map<String, Object?> get options => _map(_json["options"] ?? {}, "options");

  /// Image names the case draws: `songImage` option values and the Rainfall
  /// image.
  List<String> get imageNames => [
    for (final value in options.values)
      if (value is String && value.endsWith(".png")) value,
    if (_rainfall?["image"] case final String image) image,
  ];

  Map<String, Object?>? get _rainfall =>
      _json["rainfall"] == null ? null : _map(_json["rainfall"], "rainfall");

  /// The visualizer settings of the case.
  VisualizerSettings get settings => VisualizerSettings(
    styleId: style,
    color: parseHexColor(_string(_json["color"], "color")),
    isRainbow: _json["isRainbow"] == true,
    isGlow: _json["isGlow"] == true,
    intensity: _double(_json["intensity"], "intensity"),
    options: options,
  );

  /// Fills [extras] with the case's values. `dynLight` is set when the case
  /// fixes it; [spectrumLevel] is used otherwise.
  void applyExtras(
    VisualizerLayerExtras extras,
    CaseImages images, {
    required double spectrumLevel,
  }) {
    final starRush = _json["starRush"] == null
        ? null
        : _map(_json["starRush"], "starRush");
    final rainfall = _rainfall;
    final cutout = _json["titleCutout"] == null
        ? null
        : _map(_json["titleCutout"], "titleCutout");
    extras
      ..dimColor = parseHexColor(_string(_json["dimColor"], "dimColor"))
      ..dynLight = dynLight ?? spectrumLevel
      ..pulseEnabled = _json["pulse"] == true
      ..left = _double(_json["left"], "left")
      ..top = _double(_json["top"], "top")
      ..progressBarTop = _double(_json["progressBarTop"], "progressBarTop")
      ..progressBarLeft = _double(_json["progressBarLeft"], "progressBarLeft")
      ..logo = _json["logo"] == true ? images.logo : null
      ..imageResolver = ((name) => images.byName[name])
      ..starRush = starRush == null
          ? null
          : StarRushParams(
              intensity: _double(starRush["intensity"], "intensity"),
              visualizerIntensity: _double(
                starRush["visualizerIntensity"],
                "visualizerIntensity",
              ),
            )
      ..rainfall = rainfall == null
          ? null
          : RainfallParams(
              frequency: _double(rainfall["frequency"], "frequency"),
              speed: _double(rainfall["speed"], "speed"),
              imageScale: _double(rainfall["imageScale"], "imageScale"),
              color: parseHexColor(_string(rainfall["color"], "color")),
              image: switch (rainfall["image"]) {
                final String name => images.byName[name],
                _ => null,
              },
            )
      ..titleCutout = cutout == null
          ? null
          : ui.Rect.fromLTWH(
              _double(cutout["x"], "x"),
              _double(cutout["y"], "y"),
              _double(cutout["width"], "width"),
              _double(cutout["height"], "height"),
            );
  }
}

/// Parses `#rgb`, `#rrggbb` or `#rrggbbaa`.
ui.Color parseHexColor(String value) {
  var hex = value.startsWith("#") ? value.substring(1) : value;
  if (hex.length == 3) hex = hex.split("").map((c) => "$c$c").join();
  if (hex.length == 6) hex = "${hex}ff";
  final rgba = hex.length == 8 ? int.tryParse(hex, radix: 16) : null;
  if (rgba == null) throw FormatException("Not a hex colour: $value.");
  return ui.Color((rgba >> 8) | ((rgba & 0xFF) << 24));
}

Map<String, Object?> _map(Object? value, String name) {
  if (value is Map<String, Object?>) return value;
  throw FormatException("`$name` must be an object.");
}

String _string(Object? value, String name) {
  if (value is String) return value;
  throw FormatException("`$name` must be a string.");
}

int _int(Object? value, String name) {
  if (value is num) return value.toInt();
  throw FormatException("`$name` must be a number.");
}

double _double(Object? value, String name) {
  if (value is num) return value.toDouble();
  throw FormatException("`$name` must be a number.");
}
