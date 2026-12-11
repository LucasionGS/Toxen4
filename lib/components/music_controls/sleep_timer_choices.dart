import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_action_sheet.dart";
import "../../theme/kit/toxen_menu.dart";
import "../../toxen/sleep_timer.dart";
import "time_format.dart";

/// What the sleep timer menu and sheet offer, in their order.
enum SleepTimerChoice {
  /// Turns the timer off.
  off("Off"),

  /// Stops after 15 minutes.
  minutes15("15 minutes", Duration(minutes: 15)),

  /// Stops after 30 minutes.
  minutes30("30 minutes", Duration(minutes: 30)),

  /// Stops after 45 minutes.
  minutes45("45 minutes", Duration(minutes: 45)),

  /// Stops after 60 minutes.
  minutes60("60 minutes", Duration(minutes: 60)),

  /// Stops after 90 minutes.
  minutes90("90 minutes", Duration(minutes: 90)),

  /// Stops when the current song ends.
  endOfSong("End of song");

  const SleepTimerChoice(this.label, [this.duration]);

  /// Text of the menu row or sheet button.
  final String label;

  /// Length of the countdown; `null` for [off] and [endOfSong].
  final Duration? duration;

  /// Applies the choice to [timer].
  void apply(SleepTimer timer) {
    final length = duration;
    if (length != null) {
      timer.start(length);
    } else if (this == endOfSong) {
      timer.startAtEndOfSong();
    } else {
      timer.cancel();
    }
  }

  /// Whether the menu marks the choice for [timer]: "Off" while no timer
  /// runs and "End of song" while that one does. A countdown isn't marked,
  /// its time left is shown instead.
  bool isCurrent(SleepTimer timer) => switch (this) {
    off => !timer.isActive,
    endOfSong => timer.mode == SleepTimerMode.endOfSong,
    _ => false,
  };
}

/// The tooltip text for [timer]: what it does and, for a countdown, the time
/// left.
String describeSleepTimer(SleepTimer timer) => switch (timer.mode) {
  SleepTimerMode.off => "Sleep timer",
  SleepTimerMode.endOfSong => "Sleep timer: stops at the end of the song",
  SleepTimerMode.countdown =>
    "Sleep timer: stops in "
        "${formatTimestamp(timer.remaining.value ?? Duration.zero)}",
};

/// The rows of the desktop sleep timer menu.
List<ToxenMenuEntry> sleepTimerMenuEntries(SleepTimer timer) => [
  for (final choice in SleepTimerChoice.values)
    ToxenMenuItem(
      label: choice.label,
      selected: choice.isCurrent(timer),
      onPressed: () => choice.apply(timer),
    ),
];

/// Opens the phone's sleep timer sheet and applies the chosen option.
Future<void> showSleepTimerSheet(BuildContext context, SleepTimer timer) async {
  final picked = await showToxenActionSheet<SleepTimerChoice>(
    context,
    title: "Sleep timer",
    message: timer.isActive ? describeSleepTimer(timer) : null,
    actions: [
      for (final choice in SleepTimerChoice.values)
        ToxenActionSheetAction(
          label: choice.label,
          value: choice,
          icon: choice == SleepTimerChoice.off ? "x" : "moon",
          enabled: choice != SleepTimerChoice.off || timer.isActive,
        ),
    ],
  );
  picked?.apply(timer);
}
