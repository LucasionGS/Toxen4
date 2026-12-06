import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_layout_scope.dart";
import "../../mobile/mobile_form_factor.dart";
import "../timeline/timeline_view.dart";

/// How the editor arranges itself.
enum EditorLayoutKind {
  /// The preview with the inspector on its right, and the timeline docked
  /// below. Used from [MobileFormFactor.twoPaneMinWidth] wide, and on any
  /// tablet that shows two panes.
  wide,

  /// A phone held upright: an app bar, the preview at about 35 % of the
  /// height, the transport, the timeline, an add button, and the inspector
  /// as a bottom sheet.
  phone,

  /// A phone on its side: the preview shrinks to a strip, and the
  /// inspector is a side sheet.
  phoneLandscape,
}

/// The layout and input model for the screen the editor is on.
@immutable
final class EditorLayoutSpec {
  /// Creates a spec.
  const EditorLayoutSpec(this.kind, this.input);

  final EditorLayoutKind kind;

  /// Mouse in the desktop layout family, touch in the mobile one
  /// (`ToxenLayoutScope.isMobileOf`). A tablet gets [EditorLayoutKind.wide]
  /// with touch.
  final TimelineInput input;

  /// The spec for [context]'s screen. It is wide from
  /// [MobileFormFactor.twoPaneMinWidth] or when
  /// [MobileFormFactor.of] is `twoPane`. Below that it is
  /// [EditorLayoutKind.phoneLandscape] when wider than tall, and
  /// [EditorLayoutKind.phone] otherwise. A narrow desktop window gets the
  /// phone layouts with the mouse.
  static EditorLayoutSpec of(BuildContext context) {
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final size = MediaQuery.sizeOf(context);
    final input = isMobile ? TimelineInput.touch : TimelineInput.mouse;
    final isWide =
        size.width >= MobileFormFactor.twoPaneMinWidth ||
        (isMobile && MobileFormFactor.of(context) == MobileFormFactor.twoPane);
    if (isWide) return EditorLayoutSpec(EditorLayoutKind.wide, input);
    if (size.width > size.height) {
      return EditorLayoutSpec(EditorLayoutKind.phoneLandscape, input);
    }
    return EditorLayoutSpec(EditorLayoutKind.phone, input);
  }

  @override
  bool operator ==(Object other) =>
      other is EditorLayoutSpec && other.kind == kind && other.input == input;

  @override
  int get hashCode => Object.hash(kind, input);
}
