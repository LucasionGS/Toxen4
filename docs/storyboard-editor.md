# Storyboard editor: structure and build plan

This is the structure of the overhauled storyboard editor: what each file owns, the contracts between files, and how the work is split. The design brief (layouts and interactions) is in the S1–S5 phases of the editor overhaul. Skeleton files carry the contracts, and `// TODO(builder)` marks each body still to write.

## Tree

```
lib/components/storyboard_editor/
  storyboard_editor.dart            StoryboardEditor entry widget: listens to StoryboardEditorController.active, ticker -> session.onFrame,
                                    Focus + EditorKeys, Ogg warning, picks Desktop/MobileEditorLayout via EditorLayoutSpec   [D rewrites]
  storyboard_editor_controller.dart StoryboardEditorController: static active/open/close only; app wiring (shell mode, editorLock,
                                    playSong, runtime reload on close); owns one StoryboardEditorSession                     [D rewrites]
  storyboard_editor_session.dart    StoryboardEditorSession: state + host glue (load/save, onFrame follow + publish, numpad, tempo, peaks)
  storyboard_editor_host.dart       StoryboardEditorHost interface + PlayerStoryboardEditorHost (player, runtime, storage, media tools)
  editor_keys.dart                  EditorKeys: keyboard map + shortcut-sheet rows
  editor_back.dart                  EditorBackHandlers: Android back goes to layout handlers (phone inspector sheet) before closing
  bpm_tapper.dart, numpad_pulses.dart  kept (pure)
  model/                            pure editing core: no widgets, only foundation ChangeNotifier
    editor_event.dart               EventId (extension type), EditorEvent
    editor_document.dart            EditorDocument (immutable; base Storyboard header + sorted events), to/fromStoryboard
    editor_selection.dart           EditorSelection value (ids + primary)
    editor_command.dart             EditorCommand base, EditResult, EditContext
    editor_commands.dart            AddEvents, DeleteEvents, MoveEvents, SetEventTimes, DuplicateEvents, SplitEvents,
                                    SplitEvent, SetComponent, SetArgument, SetOnce, SetTempo
    editor_history.dart             EditorHistory (document snapshots, coalescing by key + window)
    editor_clipboard.dart           EditorClipboard (+ shared app-wide instance)
    beat_grid.dart                  BeatGrid, GridDivision, GridLine (snap, steps, bar.beat, ruler lines)
    editor_viewport.dart            EditorViewport (scrollMs, msPerPx, scrollY, follow)
    editor_state.dart               EditorState: document, selection, grid prefs, extra lanes, path drawing mode, execute/gestures/undo
    point_data.dart                 PointData: pure helpers for point and path values (clamp, round, append, remove, replace)
    editor_actions.dart             extension EditorActions: delete/duplicate/copy/cut/paste/nudge/split/addEventAt
    component_catalog.dart          ComponentCategory (lane order, icon, colour), ComponentCatalog (category, defaults, range, ClipSummary)
  timeline/
    timeline_metrics.dart           TimelineMetrics.desktop / .touch (pure)
    timeline_hit.dart               sealed TimelineHit: RulerHit, ClipHit(part), LaneHit, EmptyHit
    lane_layout.dart                LaneLayout.compute: lanes, sub-row packing, clipRect, hitTest, clipsIn (pure)
    timeline_view.dart              TimelineView (public widget), TimelineInput, TimelineInputHost interface
    timeline_drag.dart              TimelineOverlay (hover/marquee/snap line), DragModifiers, TimelineDrag (move/resize/marquee/scrub)
    timeline_painter.dart           TimelinePainter: ruler, waveform, lanes, clips + labels, overlay, playhead
    timeline_mouse_input.dart       desktop mouse model
    timeline_touch_input.dart       touch model
    lane_headers.dart               lane header column + "+ Add lane"
    timeline_menu.dart              TimelineMenuAction, timelineMenuActions, showTimelineMenu (menu or sheet)
  inspector/
    event_inspector.dart            EventInspector (selection -> editors; none -> StoryboardSettingsPanel)
    event_time_fields.dart          start/end/length fields with Set to playhead / Go
    argument_editor.dart            ArgumentField + ArgumentEditor (dispatch per ComponentArgumentType)
    editors/                        number_, color_, choice_, image_, point_, path_argument_editor.dart
    component_picker.dart           ComponentPicker, showComponentPicker, ComponentSelectField
    storyboard_settings_panel.dart  no-selection panel
  tempo/
    tap_tempo.dart                  TapTempo (ChangeNotifier over BpmTapper, 10 s reset; implemented)
    tap_box.dart                    TapBox (replaces BpmFinder)
    tempo_panel.dart                TempoPanel + showTempoSheet
    grid_buttons.dart               TempoButton (popover), SnapButton
  layouts/
    editor_layout_kind.dart         EditorLayoutKind {wide, phone, phoneLandscape} + EditorLayoutSpec.of(context) (implemented)
    desktop_editor_layout.dart      DesktopEditorLayout (top bar, preview, transport, TimelineDock, inspector column)
    mobile_editor_layout.dart       MobileEditorLayout (app bar, preview, transport, timeline, FAB, InspectorSheet)
    editor_bars.dart                EditorTopBar, MobileEditorAppBar, TransportBar
    editor_panels.dart              TimelineDock (resizable), InspectorSheet (+ InspectorSheetState)
    editor_dialogs.dart             showShortcutSheet, showOggWarning, confirmCloseEditor
    storyboard_preview.dart         StoryboardPreview (BackgroundStack on the shared scene, plus PreviewHandles when given a session)
    preview_handles.dart            PreviewHandles: draggable point handles and the editable path on the preview
    inflated_stack.dart             InflatedStack: a Stack that takes pointer events a little outside its box (edge handles)
  waveform/
    waveform_source.dart            WaveformSource, WaveformPeaks, NoWaveformSource (implemented)
    decoded_waveform_source.dart    DecodedWaveformSource over a WaveformDecoder, with a WaveformCache (implemented)
    peak_reducer.dart               PeakReducer: 16-bit PCM chunks -> normalised 10 ms peaks
    waveform_cache.dart             WaveformMedia, WaveformCache (app data `waveforms/<hash>.peaks`, keyed by path, size, mtime)
    io_waveform_decoder.dart        IoWaveformDecoder: ffmpeg piped s16le at 8 kHz, else the Rust decoder to a temp WAV
    wav_peaks.dart                  reduceWavFile (run in an isolate)
    waveform_source_factory*.dart   createWaveformSource: io builds the real source, web gives NoWaveformSource
```

Old files that go away: `editor_toolbar.dart`, `event_dialog.dart`, `timeline_canvas.dart`, `timeline_geometry.dart`, `storyboard_history.dart` and `bpm_finder.dart`, plus `test/components/storyboard_editor/timeline_geometry_test.dart` and the `StoryboardHistory` group in `editor_logic_test.dart`. Parcel D deletes them when it rewrites the controller and the entry widget. Until then the old editor still runs, and the new files sit beside it.

## Boundaries

| Layer | May import | Must not import |
|---|---|---|
| `model/` | `toxen/storyboard/*`, `flutter/foundation`, each other | widgets, `ToxenScope`, host, session, `timeline/` |
| `timeline/lane_layout.dart`, `timeline_metrics.dart`, `timeline_hit.dart` | `model/`, `dart:ui` | widgets |
| `timeline/` widgets | `model/`, session, host interface, `waveform/`, `theme/` | `inspector/`, `layouts/`, controller |
| `inspector/`, `tempo/` | `model/`, session, host interface, `theme/kit`, `edit_song/background_file_*`, `visualizers/visualizer_registry.dart` | `timeline/`, `layouts/`, controller |
| `layouts/`, `editor_keys.dart` | everything above | controller (the entry passes `onClose`) |
| `storyboard_editor.dart` | controller, layouts, `ToxenScope` | |
| outside the folder | only `storyboard_editor.dart` (`StoryboardEditor`) and `storyboard_editor_controller.dart` (`open`, `active`) | anything else |

Rules:
- Every document change goes through `EditorState.execute` or a gesture (`beginGesture` / `updateGesture` / `endGesture`). No widget edits a `StoryboardEvent` list directly.
- The player, runtime and storage are reached only through `StoryboardEditorHost`. Nothing below the entry widget reads `ToxenScope`, except `StoryboardPreview` and kit widgets.
- The timeline reaches the inspector and the pickers only through callbacks (`pickComponent`, `onOpenInspector`). The layouts wire them.

## Contracts (summary)

- **Ids.** `EventId` is an extension type over int, given out by `EditorState.newId()` and never reused in a session. `EditorDocument.events` is always sorted by start, and stable for equal starts.
- **Commands.** `EditorCommand.apply(doc, selection, ctx) -> EditResult` is pure. Undo restores the snapshot from before, so there are no inverse commands. A gesture re-applies its command from the document where it started, so a drag's command carries the total delta. Ids made beforehand (`AddEvents.ids`, `DuplicateEvents.copyIds`) keep ids stable across re-applies. Two commands in a row with equal `coalesceKey` within `EditorHistory.coalesceWindow` (1 s) merge into one step. Nudges, typing in one field and BPM edits use this.
- **Dirty.** `isDirty` is `!identical(document, savedDocument)`, so undoing back to the saved state makes it clean.
- **Viewport.** x is lane-area px: `xOf(ms) = (ms - scrollMs) / msPerPx`. User scrolling stops following, and zoom keeps it. While playing, `session.onFrame` calls `follow(playhead)`, which keeps the playhead at 30 % of the width.
- **Lanes.** One lane per component id present plus `extraLanes`, ordered by `ComponentCategory` (Background, Visualizer, Text, Pulse, Effects, Hue, Other), then registry order. Overlaps pack greedily into sub-rows. Canvas y = `tracksTop + lane y - scrollY`.
- **Host.** `StoryboardEditorHost`: position, duration, isPlaying, playbackChanges, playbackRate, seek/play/pause, `showStoryboard` (preview), `loadStoryboard`/`saveStoryboard` (they notify on failure; `loadStoryboard` returns null for no storyboard and throws `ToxenException` for a missing or broken file, which the session keeps as `loadError`: the editor shows a banner and Save asks before replacing the file), Ogg warning/convert, `imageSource`, `song`.
- **Waveform.** `WaveformSource.peaksFor(Song) -> WaveformPeaks?`. The session loads `peaks`, and the timeline hides the track while it is null. A real source plugs in through the session's constructor, with no change to the timeline.

## Data flow

```
pointer (TimelineMouseInput / TimelineTouchInput)
  -> TimelineInputHost.hitTest (LaneLayout) -> TimelineDrag
  -> EditorState.beginGesture / updateGesture(MoveEvents…) / endGesture   (keys: EditorKeys -> EditorActions -> execute)
  -> EditorState: new EditorDocument, revision++, notifyListeners
       -> inspector / headers rebuild (ListenableBuilder on state)
       -> TimelineView re-computes LaneLayout (memo by document identity + extraLanes)
  -> next frame: session.onFrame: viewport.follow; revision changed -> host.showStoryboard(document.toStoryboard()) (live preview)
       -> frame++ (only while playing, or when the position, duration or revision changed) -> TimelinePainter repaints (repaint: frame + state + viewport + overlay)
save: TopBar/Ctrl+S -> session.save -> host.saveStoryboard(document.toStoryboard()) -> serializeStoryboard (byte-faithful) -> state.markSaved
```

## Decisions and refinements to the spec

| Topic | Decision | Why |
|---|---|---|
| Controller | Split it. `StoryboardEditorController` keeps `active`/`open`/`close` (same call sites in `files_media_tab.dart` and the shells) and does only the app wiring. The editing logic is in `StoryboardEditorSession` over a host interface, and the pure state is in `EditorState`. | The session and layouts are testable with a fake host, which mirrors `SubtitleEditorHost`. The new files compile beside the old editor until D swaps over. |
| Undo | Document snapshots, not inverse commands | Immutable documents share their events, so a step is cheap and there are no inverse bugs |
| Tempo undo | `SetTempo` is undoable (Toxen3's wasn't) | The brief says every edit is a command |
| Alt conflict | The brief gives Alt to both duplicate and snap bypass. Here **Alt+drag duplicates**, and **Shift held during a drag skips snapping**. Shift or Ctrl at the press still toggles the selection. | One key can't do both |
| Moving across lanes | Clips move only horizontally | A component has exactly one lane, and sub-rows come from packing |
| Lane category | Derived in `ComponentCatalog` from an explicit table, then id prefixes. No change to the registry. Unknown ids go in an "Other" lane. | Keeps `toxen/storyboard` untouched |
| New event length | One bar (4 beats). `defaultData` gives white colours and true booleans. | |
| Numpad pulses | `execute(AddEvents)` then merged `SetEventTimes`, not a gesture | Several digits can be held at once |
| Preview | The editor embeds `StoryboardPreview` (a `BackgroundStack` on the shared scene) in its preview area. The shells skip their full-window `BackgroundStack`, and on desktop the `MusicControls` too, while `shell.mode == InteractionMode.storyboardEditor`. | A true scaled preview instead of a crop behind panels. Only one stack may tick the scene. |
| Layout choice | `EditorLayoutSpec.of`: wide from 840 dp (or a two-pane foldable), else phoneLandscape when wider than tall, else phone. The input is touch in the mobile family and mouse otherwise. | Tablets get the wide layout with touch, and narrow desktop windows still work |
| Clipboard | App-wide `EditorClipboard.shared`. Copies drop `source`. | Paste works across songs, and `$variables` aren't copied into other files |
| Prefs | Division, snap, follow and dock height last for the session only | Not in the file format. `SettingKeys` can persist them later. |

## Point and path arguments, and the preview handles

`ComponentArgumentType.point` is `[x, y]` and `.path` is `[[x, y], ...]`, both as fractions of the background (x 0 is the left edge and 1 the right, y 0 the top and 1 the bottom). `ComponentArgument.defaultValue` gives a new event its starting value, and an unset argument is shown as that default, as the component uses it. The laser is the first user (`projector`, `center`, `path`).

**Inspector.** `PointArgumentEditor` has X and Y fields (0 to 1, three decimals, clamped), and `PathArgumentEditor` shows the point count with "Draw on preview", "Remove last" and "Clear". Both write through the same `SetArgument` as every other editor, so edits in a row merge into one undo step. Differing values show "Mixed". Drawing needs a single selected event, so with several selected only "Clear" is on.

**Preview handles.** With exactly one event selected whose component has point or path arguments, `PreviewHandles` draws them over the scene, inside the window-sized box that the `FittedBox` scales, so local coordinates are window pixels and a fraction is `local / window size`, clamped to 0..1.

| What | How |
|---|---|
| Point argument | A ringed handle in its own colour with the argument's name. Drag it. |
| Path argument | A dashed polyline in the accent colour through dot handles, with a faint closing segment, and the name at the first dot. Drag a dot. |
| Draw mode | "Draw on preview" sets `EditorState.drawingPath` to the argument. A click or tap on empty preview space adds a point. A right-click, or a long-press on touch, on a dot removes it. Esc, or any change of selection, stops it. |
| Sizes | Hit targets are 28 px with a mouse and 44 px on touch (the mobile layout family), whatever the preview's scale. The cursor is a move cursor. |
| Pass-through | Nothing is hit-testable except the handles, and the whole preview while drawing, so a preview without a selection to edit behaves as before. |

**Undo.** A drag is `beginGesture`, then `updateGesture(SetArgument(...))` for every move and `endGesture`, so one drag is one undo step ("Change projector"). Adding or removing a path point is `execute(SetArgument(..., merges: false))`, one step per click, because merging clicks within a second would make "undo" take back several points.

**State.** Draw mode is view state in `EditorState` (`drawingPath`, `setDrawingPath`), not saved and not undone. Inspector and preview both listen to the state, and neither holds it.

## Parcel plan

Wave 1 is **A** alone, because everything else needs working state to test against. Wave 2 is **B, C and D** in parallel, each in its own worktree. The main session merges, then runs the parity screenshots and the reviewer.

### A: Core model (`builder`, about 45 calls)
- **Owns:** `model/*` (all bodies), `timeline/lane_layout.dart`, `timeline/timeline_metrics.dart`, `timeline/timeline_hit.dart`, `storyboard_editor_session.dart`, `storyboard_editor_host.dart` (moves `_load`, `save` and `convertToOgg` out of the old controller into `PlayerStoryboardEditorHost`; the old controller keeps its copies until D), and the new tests `test/components/storyboard_editor/model/*_test.dart`, `lane_layout_test.dart` and `session_test.dart` (with a fake host).
- **Verify:** tests for the document round trip (`toStoryboard` keeps `source`, and saving an untouched file through `serializeStoryboard` gives the same bytes); each command (clamping, min length, ids, selection); gesture coalescing and cancel; key coalescing in the window; undo and redo restoring the selection; dirty after undo-to-saved; BeatGrid snap, steps, bar.beat and line thinning; viewport conversions, zoom anchor, follow and clamps; lane order, packing, hit-test parts and handles, marquee; the clipboard; session load/save/publish-once-per-frame and numpad with the fake host. Run `flutter analyze` and `flutter test`.

### B: Timeline widget (`builder-opus`: gestures, drag state)
- **Owns:** `timeline/timeline_view.dart`, `timeline_drag.dart`, `timeline_painter.dart`, `timeline_mouse_input.dart`, `timeline_touch_input.dart`, `lane_headers.dart`, `timeline_menu.dart`, and the tests `test/components/storyboard_editor/timeline/*_test.dart`.
- **Verify:** unit tests of `TimelineDrag` with a fake `TimelineInputHost` (move a selection with snapping, Shift bypass, Alt duplicate with stable ids, resize, marquee add, scrub seeks); widget tests that a click selects, a drag moves with one undo step, Ctrl+wheel zooms at the cursor, and a touch pinch zooms while a long-press drag moves. Check a headless screenshot of a test harness with clips and labels.

### C: Inspector, picker, tempo (`builder`)
- **Owns:** `inspector/**`, `tempo/tap_box.dart`, `tempo/tempo_panel.dart`, `tempo/grid_buttons.dart` (`tap_tempo.dart` is done; C may adjust it), and the tests `test/components/storyboard_editor/inspector/*_test.dart`.
- **Verify:** widget tests that each argument type writes the right value (ints for whole numbers, `[r,g,b,255]` colours, removal on clear); that typing in one field makes one undo step; mixed values with multi-select; that the picker returns an id; that Apply BPM runs `SetTempo`.

### D: Shells, entry, cut-over (`builder`)
- **Owns:** `layouts/**`, `editor_keys.dart`, rewrites of `storyboard_editor.dart` and `storyboard_editor_controller.dart` (it becomes the thin wiring over `PlayerStoryboardEditorHost` and the session), deleting the old files listed above, `test/components/storyboard_editor/editor_logic_test.dart` (dropping the history group), `lib/components/shell/toxen_shell.dart` and `lib/components/mobile/mobile_shell.dart` (no `BackgroundStack` or desktop `MusicControls` in editor mode; the editor gets the full body height on phones), `tool/parity_screens/screens/storyboard_editor_screens.dart`, `tool/fixtures/parity_screens.json`, and `tool/tabler_icons/icons.txt` plus `assets/icons/tabler/` (new icons: `sparkles activity help keyboard player-skip-forward zoom-in zoom-out metronome magnet magnet-off arrow-autofit-right adjustments wave-sine`; run `tool/tabler_icons/copy_icons.sh <Toxen3>/node_modules/@tabler/icons/icons/outline`).
- **Verify:** layout widget tests with a fake host (wide, phone and landscape each build; Ctrl+Z, Del and Space go through `EditorKeys`; Close with unsaved changes asks first). Parity screens: keep `j-storyboard-editor`, `x-storyboard-warning` and `m-storyboard-editor`. Replace `x-event-dialog` with `x-storyboard-inspector` (desktop with the first event selected, via `session.state.select`). Add `t-storyboard-editor` (1280×800 mobile) and `m-storyboard-inspector` (phone, sheet at peek). Check the screenshots headless.

Shared files that only D or the main session touch: the shells, the parity fixtures, `icons.txt` and assets, `STRUCTURE.md`. No parcel touches `pubspec.yaml`.

## Where does new X go?

| New… | Goes in |
|---|---|
| Edit operation | a subclass in `model/editor_commands.dart`, plus a helper in `editor_actions.dart` if keys or menus use it |
| Keyboard shortcut | `editor_keys.dart` (`handle`, plus a row in `mouseShortcuts`) |
| Context-menu entry | `timeline/timeline_menu.dart` |
| Argument type | an editor in `inspector/editors/`, plus one case in `ArgumentEditor` (and a handle in `PreviewHandles` if it has a place on the preview) |
| Component category or lane order | `ComponentCategory` and `ComponentCatalog.category` |
| Waveform decoder | a `WaveformSource` implementation, passed to `StoryboardEditorSession` |
| Layout variant | `layouts/`, plus a case in `EditorLayoutSpec.of` |
