import "package:material_ui/material_ui.dart";
import "package:toxen/components/edit_song/background_file_source.dart";
import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_host.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/components/storyboard_editor/timeline/lane_layout.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_drag.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_hit.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_metrics.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_painter.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_view.dart";
import "package:toxen/components/storyboard_editor/waveform/waveform_source.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

/// A host with a playhead the tests set, recording seeks and play/pause.
class FakeTimelineHost implements StoryboardEditorHost {
  final _changes = ValueNotifier<int>(0);

  /// What `loadStoryboard` gives.
  Storyboard? loaded;

  final seeks = <Duration>[];
  int plays = 0;
  int pauses = 0;

  @override
  final Song song = Song(uid: "timeline-test-song");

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
  Future<void> play() async {
    plays++;
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    pauses++;
    isPlaying = false;
  }

  @override
  void showStoryboard(Storyboard storyboard) {}

  @override
  Future<Storyboard?> loadStoryboard() async => loaded;

  @override
  Future<bool> saveStoryboard(Storyboard storyboard) async => true;

  @override
  bool get needsOggWarning => false;

  @override
  bool get canConvertToOgg => false;

  @override
  Future<bool> convertToOgg() async => false;

  @override
  BackgroundFileSource get imageSource => SongImageSource(song);
}

/// A waveform source that gives [peaks].
class FakeWaveform implements WaveformSource {
  /// Creates the source.
  const FakeWaveform(this.peaks);

  final WaveformPeaks? peaks;

  @override
  Future<WaveformPeaks?> peaksFor(Song song) async => peaks;
}

/// A loaded session over [host] with [events], with its own clipboard.
Future<StoryboardEditorSession> loadedSession(
  FakeTimelineHost host,
  List<StoryboardEvent> events, {
  double bpm = 120,
  WaveformSource waveform = const NoWaveformSource(),
}) async {
  host.loaded = Storyboard(events: events, bpm: bpm);
  final session = StoryboardEditorSession(
    host: host,
    state: EditorState(clipboard: EditorClipboard()),
    waveform: waveform,
  );
  await session.load();
  return session;
}

/// A [TimelineInputHost] without widgets, for driving `TimelineDrag` and the
/// menu directly. The canvas is [canvasSize], with the desktop or touch
/// metrics.
class FakeTimelineView implements TimelineInputHost {
  /// Creates the view of [session] and sizes its viewport.
  FakeTimelineView(
    this.session, {
    this.metrics = TimelineMetrics.desktop,
    this.canvasSize = const Size(1000, 300),
  }) {
    state.viewport.setExtent(
      width: canvasSize.width,
      height: canvasSize.height - tracksTop,
      contentHeight: layout.contentHeight,
    );
  }

  @override
  final StoryboardEditorSession session;

  @override
  final TimelineMetrics metrics;

  @override
  final Size canvasSize;

  @override
  final overlay = TimelineOverlay();

  /// What [pickComponent] answers.
  String? pickedComponent;

  /// The ids [openInspector] was called with.
  final opened = <EventId>[];

  @override
  EditorState get state => session.state;

  @override
  LaneLayout get layout => LaneLayout.compute(
    state.document,
    extraLanes: state.extraLanes,
    metrics: metrics,
  );

  @override
  double get tracksTop => metrics.tracksTop(hasWaveform: session.peaks != null);

  @override
  TimelineHit hitTest(Offset point) => layout.hitTest(
    point,
    state.viewport,
    tracksTop: tracksTop,
    withHandles: timelineHandleIds(state.selection, metrics),
  );

  @override
  Future<String?> pickComponent(BuildContext context) async => pickedComponent;

  @override
  void openInspector(EventId id) => opened.add(id);

  /// The canvas centre of event [id]'s clip.
  Offset centerOf(EventId id) {
    final layout = this.layout;
    return layout
        .clipRect(layout.clipOf(id)!, state.viewport, tracksTop: tracksTop)
        .center;
  }

  /// The canvas rectangle of event [id]'s clip.
  Rect rectOf(EventId id) {
    final layout = this.layout;
    return layout.clipRect(
      layout.clipOf(id)!,
      state.viewport,
      tracksTop: tracksTop,
    );
  }
}

/// The start of the event [id] in milliseconds.
double startOf(EditorState state, EventId id) =>
    state.document.byId(id)!.startMs;

/// The end of the event [id] in milliseconds.
double endOf(EditorState state, EventId id) => state.document.byId(id)!.endMs;
