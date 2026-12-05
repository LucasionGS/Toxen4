import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../shell/toxen_scope.dart";

/// Light haptic feedback for the touch gestures of the mobile layout: a
/// committed swipe, play/pause, a long press and a reorder drop.
///
/// Only Android and iOS buzz: the forced mobile layout of a desktop and
/// narrow web windows have no motor, and a desktop's platform channel would
/// only log the call. The platform comes from the nearest `ToxenScope`; with
/// none above nothing happens.
abstract final class MobileHaptics {
  /// A tick for a choice that took effect: a skip, a reorder drop.
  static void selection(BuildContext context) {
    if (_hasMotor(context)) unawaited(HapticFeedback.selectionClick());
  }

  /// A short tap for a press that changes playback or opens a menu.
  static void light(BuildContext context) {
    if (_hasMotor(context)) unawaited(HapticFeedback.lightImpact());
  }

  static bool _hasMotor(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<ToxenScope>()
          ?.services
          .platform
          .isMobile ??
      false;
}
