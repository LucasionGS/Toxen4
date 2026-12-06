import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/editor_viewport.dart";

EditorViewport _viewport() {
  return EditorViewport(msPerPx: 10)
    ..setExtent(width: 1000, height: 200, contentHeight: 500)
    ..setDuration(const Duration(seconds: 60));
}

void main() {
  test("x and time convert both ways", () {
    final viewport = _viewport()..scrollTo(2000);
    expect(viewport.xOf(2000), 0);
    expect(viewport.xOf(3000), 100);
    expect(viewport.timeAt(100), 3000);
    expect(viewport.timeAt(viewport.xOf(7777)), closeTo(7777, 1e-9));
    expect(viewport.endMs, 12000);
  });

  test("the zoom starts within the limits", () {
    expect(EditorViewport(msPerPx: 0.01).msPerPx, EditorViewport.minMsPerPx);
    expect(EditorViewport(msPerPx: 9999).msPerPx, EditorViewport.maxMsPerPx);
    expect(EditorViewport().msPerPx, EditorViewport.defaultMsPerPx);
  });

  group("scrolling", () {
    test("never goes before 0 or far past the end", () {
      final viewport = _viewport();
      viewport.scrollTo(-500);
      expect(viewport.scrollMs, 0);
      viewport.scrollTo(1e9);
      // The song's end is at 90 % of the width
      expect(viewport.scrollMs, 51000);
      expect(viewport.xOf(60000), 900);
    });

    test("without a known duration there is no upper limit", () {
      final viewport = EditorViewport(msPerPx: 10)
        ..setExtent(width: 1000, height: 200, contentHeight: 500)
        ..scrollTo(1e6);
      expect(viewport.scrollMs, 1e6);
    });

    test("a short song can't be scrolled", () {
      final viewport = _viewport()..setDuration(const Duration(seconds: 5));
      viewport.scrollTo(3000);
      expect(viewport.scrollMs, 0);
    });

    test("scrolling stops following, and following can be turned on", () {
      final viewport = _viewport();
      expect(viewport.isFollowing, isTrue);
      viewport.scrollByPx(50);
      expect(viewport.scrollMs, 500);
      expect(viewport.isFollowing, isFalse);
      viewport.isFollowing = true;
      expect(viewport.isFollowing, isTrue);
    });

    test("vertical scrolling is clamped to the content", () {
      final viewport = _viewport();
      viewport.scrollYBy(100);
      expect(viewport.scrollY, 100);
      viewport.scrollYBy(1000);
      expect(viewport.scrollY, 300);
      viewport.scrollYBy(-1000);
      expect(viewport.scrollY, 0);
      expect(viewport.isFollowing, isTrue);
    });

    test("a smaller extent pulls the scroll back in", () {
      final viewport = _viewport()..scrollYBy(300);
      viewport.setExtent(width: 1000, height: 200, contentHeight: 250);
      expect(viewport.scrollY, 50);
      viewport.setExtent(width: 1000, height: 200, contentHeight: 100);
      expect(viewport.scrollY, 0);
    });

    test("setExtent and setDuration notify only on a change", () {
      final viewport = _viewport();
      var count = 0;
      viewport.addListener(() => count++);
      viewport.setExtent(width: 1000, height: 200, contentHeight: 500);
      viewport.setDuration(const Duration(seconds: 60));
      expect(count, 0);
      viewport.setExtent(width: 800, height: 200, contentHeight: 500);
      expect(count, 1);
    });
  });

  group("zoomBy", () {
    test("keeps the time under the anchor in place", () {
      final viewport = _viewport()..scrollTo(20000);
      final before = viewport.timeAt(400);
      viewport.zoomBy(0.5, anchorX: 400);
      expect(viewport.msPerPx, 5);
      expect(viewport.timeAt(400), closeTo(before, 1e-9));
      final other = viewport.timeAt(100);
      viewport.zoomBy(2, anchorX: 100);
      expect(viewport.msPerPx, 10);
      expect(viewport.timeAt(100), closeTo(other, 1e-9));
    });

    test("without an anchor it zooms around the centre", () {
      final viewport = _viewport()..scrollTo(20000);
      final centre = viewport.timeAt(500);
      viewport.zoomBy(0.5);
      expect(viewport.timeAt(500), closeTo(centre, 1e-9));
    });

    test("while following it zooms around the playhead's place", () {
      final viewport = _viewport();
      viewport.follow(30000);
      final playhead = viewport.timeAt(300);
      expect(playhead, 30000);
      viewport.zoomBy(0.5);
      expect(viewport.timeAt(300), closeTo(30000, 1e-9));
      expect(viewport.isFollowing, isTrue);
    });

    test("stays within the limits", () {
      final viewport = _viewport();
      viewport.zoomBy(1e9);
      expect(viewport.msPerPx, EditorViewport.maxMsPerPx);
      viewport.zoomBy(1e-9);
      expect(viewport.msPerPx, EditorViewport.minMsPerPx);
    });

    test("a zoom at a limit does not notify", () {
      final viewport = _viewport()..zoomBy(1e-9);
      var count = 0;
      viewport.addListener(() => count++);
      viewport.zoomBy(0.5);
      expect(count, 0);
    });
  });

  test("fit fills the width", () {
    final viewport = _viewport();
    viewport.fit(2000, 12000);
    expect(viewport.msPerPx, 10);
    expect(viewport.scrollMs, 2000);
    viewport.fit(5000, 5100);
    expect(viewport.msPerPx, EditorViewport.minMsPerPx);
    expect(viewport.scrollMs, 5000);
  });

  group("reveal", () {
    test("does nothing for a time in view", () {
      final viewport = _viewport();
      viewport.reveal(5000);
      expect(viewport.scrollMs, 0);
    });

    test("scrolls the least distance, leaving a margin", () {
      final viewport = _viewport();
      viewport.reveal(12000);
      // 24 px of margin is 240 ms
      expect(viewport.scrollMs, 2240);
      expect(viewport.xOf(12000), 976);
      viewport.reveal(1000);
      expect(viewport.scrollMs, 760);
      expect(viewport.xOf(1000), 24);
    });

    test("keeps following on", () {
      final viewport = _viewport()..reveal(20000);
      expect(viewport.isFollowing, isTrue);
    });
  });

  group("follow", () {
    test("keeps the playhead at 30 % of the width", () {
      final viewport = _viewport();
      viewport.follow(10000);
      expect(viewport.scrollMs, 7000);
      expect(viewport.xOf(10000), 300);
      viewport.follow(10500);
      expect(viewport.xOf(10500), 300);
    });

    test("stays at the start while the playhead is near it", () {
      final viewport = _viewport();
      viewport.follow(1000);
      expect(viewport.scrollMs, 0);
    });

    test("does nothing when not following", () {
      final viewport = _viewport()..scrollTo(500);
      viewport.follow(30000);
      expect(viewport.scrollMs, 500);
    });

    test("notifies only when the view moves", () {
      final viewport = _viewport();
      viewport.follow(10000);
      var count = 0;
      viewport.addListener(() => count++);
      viewport.follow(10000);
      expect(count, 0);
      viewport.follow(10100);
      expect(count, 1);
    });
  });
}
