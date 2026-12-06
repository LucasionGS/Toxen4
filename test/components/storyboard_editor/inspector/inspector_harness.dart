import "package:material_ui/material_ui.dart";
import "package:toxen/components/edit_song/background_file_source.dart";
import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_host.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_layout_scope.dart";
import "package:toxen/theme/toxen_theme_data.dart";
import "package:toxen/toxen/platform/picked_file.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "../model/model_fixtures.dart";

/// The images of a song folder, as a list.
class FakeImageSource implements BackgroundFileSource {
  /// Creates a source of [files].
  FakeImageSource(this.files);

  /// The file names.
  final List<String> files;

  @override
  Object get identity => "fake";

  @override
  Future<List<String>> listImages() async => files;

  @override
  ImageProvider? previewOf(String file) => null;

  @override
  bool get canAdd => false;

  @override
  Future<String> addFile(PickedFile file) => throw UnimplementedError();

  @override
  bool get canDelete => false;

  @override
  Future<void> deleteFile(String file) => throw UnimplementedError();
}

/// A host that only has a playhead and a folder of images.
class FakeEditorHost implements StoryboardEditorHost {
  final _changes = ValueNotifier<int>(0);

  /// The seeks asked for.
  final seeks = <Duration>[];

  @override
  final Song song = Song(uid: "inspector-test");

  @override
  Duration position = Duration.zero;

  @override
  Duration duration = const Duration(minutes: 3);

  @override
  bool isPlaying = false;

  @override
  Listenable get playbackChanges => _changes;

  @override
  double playbackRate = 1;

  @override
  Future<void> seek(Duration target) async {
    seeks.add(target);
    position = target;
  }

  @override
  Future<void> play() async => isPlaying = true;

  @override
  Future<void> pause() async => isPlaying = false;

  @override
  void showStoryboard(Storyboard storyboard) {}

  @override
  Future<Storyboard?> loadStoryboard() async => null;

  @override
  Future<bool> saveStoryboard(Storyboard storyboard) async => true;

  @override
  bool get needsOggWarning => false;

  @override
  bool get canConvertToOgg => false;

  @override
  Future<bool> convertToOgg() async => false;

  @override
  BackgroundFileSource imageSource = FakeImageSource(["bg1.jpg", "bg2.png"]);
}

/// A session, its host and the clock its state reads.
typedef SessionFixture = ({
  StoryboardEditorSession session,
  FakeEditorHost host,
  FakeClock clock,
});

/// A session over [events] with a fake host and a clock tests move by hand.
SessionFixture makeSession(
  List<StoryboardEvent> events, {
  double bpm = 120,
  Duration bpmOffset = Duration.zero,
}) {
  final host = FakeEditorHost();
  final clock = FakeClock();
  final session = StoryboardEditorSession(
    host: host,
    state: EditorState(clipboard: EditorClipboard(), clock: clock.call),
  );
  session.state.load(
    Storyboard(events: events, bpm: bpm, bpmOffset: bpmOffset),
  );
  return (session: session, host: host, clock: clock);
}

/// [child] in the Toxen theme, in a box of [width] by [height], in the touch
/// layout when [isMobile].
Widget harness(
  Widget child, {
  double width = 320,
  double height = 700,
  bool isMobile = false,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: toxenThemeData(ToxenColors.defaults),
    home: ToxenLayoutScope(
      isMobile: isMobile,
      child: Material(
        color: const Color(0xFF111111),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, height: height, child: child),
        ),
      ),
    ),
  );
}
