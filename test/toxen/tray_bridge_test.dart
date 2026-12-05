import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/media_session_bridge.dart";
import "package:toxen/toxen/platform/tray.dart";
import "package:toxen/toxen/platform/window_controller.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/tray_bridge.dart";

/// Records what the bridge shows; [click] runs a menu item.
final class _FakeTray implements Tray {
  _FakeTray({this.canShow = true});

  final bool canShow;
  List<TrayMenuItem>? items;
  void Function()? onActivate;
  String? tooltip;
  final labels = <String, String>{};
  bool isDisposed = false;

  @override
  bool get isAvailable => true;

  @override
  bool show({
    required String tooltip,
    required List<TrayMenuItem> items,
    void Function()? onActivate,
  }) {
    if (!canShow) return false;
    this.tooltip = tooltip;
    this.items = items;
    this.onActivate = onActivate;
    for (final item in items) {
      if (!item.isSeparator) labels[item.id!] = item.label!;
    }
    return true;
  }

  @override
  void setLabel(String id, String label) => labels[id] = label;

  @override
  void setTooltip(String tooltip) => this.tooltip = tooltip;

  @override
  void dispose() => isDisposed = true;

  void click(String id) =>
      items!.firstWhere((item) => item.id == id).onClick!();
}

final class _FakePlayer extends ChangeNotifier implements MediaSessionPlayer {
  final calls = <String>[];
  bool playing = false;
  Song? song;

  @override
  bool get isPlaying => playing;

  @override
  Song? get current => song;

  @override
  Future<void> toggle() async {
    calls.add("toggle");
    playing = !playing;
    notifyListeners();
  }

  @override
  Future<void> playNext() async => calls.add("next");

  @override
  Future<void> playPrev() async => calls.add("previous");

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _FakeWindow implements WindowController {
  bool visible = true;
  int closes = 0;

  @override
  bool get isVisible => visible;

  @override
  Future<void> toggleVisibility() async => visible = !visible;

  @override
  Future<void> close() async => closes++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeTray tray;
  late _FakePlayer player;
  late _FakeWindow window;
  late TrayBridge bridge;

  setUp(() {
    tray = _FakeTray();
    player = _FakePlayer();
    window = _FakeWindow();
    bridge = TrayBridge(tray: tray, player: player, window: window);
  });

  test("shows the P-12 menu", () {
    expect(bridge.start(), isTrue);
    expect(tray.items!.map((item) => item.label), [
      "Hide Toxen",
      null,
      "Play",
      "Next",
      "Previous",
      null,
      "Quit",
    ]);
    expect(tray.tooltip, "Toxen");
  });

  test("the items control the player and the window", () async {
    bridge.start();
    tray.click("playPause");
    tray.click("next");
    tray.click("previous");
    tray.click("quit");
    await pumpEventQueue();

    expect(player.calls, ["toggle", "next", "previous"]);
    expect(window.closes, 1);
    expect(tray.labels["playPause"], "Pause");
  });

  test("show/hide toggles the window and its label", () async {
    bridge.start();
    tray.click("showHide");
    await pumpEventQueue();
    expect(window.visible, isFalse);
    expect(tray.labels["showHide"], "Show Toxen");

    tray.onActivate!();
    await pumpEventQueue();
    expect(window.visible, isTrue);
    expect(tray.labels["showHide"], "Hide Toxen");
  });

  test("the tooltip names the song that plays", () {
    bridge.start();
    player
      ..song = (Song(uid: "s1")
        ..artist = "Artist"
        ..title = "Title")
      ..notifyListeners();
    expect(tray.tooltip, "Artist - Title");
  });

  test("a tray that can't show leaves the player alone", () {
    tray = _FakeTray(canShow: false);
    bridge = TrayBridge(tray: tray, player: player, window: window);
    expect(bridge.start(), isFalse);
    player.notifyListeners();
    expect(tray.labels, isEmpty);
  });

  test("NoTray shows nothing", () {
    const none = NoTray();
    expect(none.isAvailable, isFalse);
    bridge = TrayBridge(tray: none, player: player, window: window);
    expect(bridge.start(), isFalse);
  });

  test("dispose removes the icon", () {
    bridge.start();
    bridge.dispose();
    expect(tray.isDisposed, isTrue);
  });
}
