import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";

/// The tap-tempo box. It replaces `BpmFinder`, and keeps its amber look
/// (Toxen3 `BPMFinder`, design §4.29; `SB-30`). It shows the tapped tempo
/// in big digits and the tap count, with Tap and Clear buttons. Once there
/// is a tempo it adds "Apply BPM", and "Apply offset" when
/// `TapTempo.firstTapTime` is set. Each Apply runs `SetTempo`. T taps too,
/// through the editor's key handler.
class TapBox extends StatelessWidget {
  /// Creates the box for [session]'s `tempo`.
  const TapBox({super.key, required this.session, this.isTouch = false});

  final StoryboardEditorSession session;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
