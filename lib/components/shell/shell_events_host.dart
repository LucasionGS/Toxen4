import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../toxen/platform/picked_file.dart";
import "../../toxen/server/account.dart";
import "../../toxen/server/friends.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/storage/storage_selector.dart";
import "../../toxen/sync/sync_engine.dart";
import "../../toxen/toxen3_import_gate.dart";
import "../import_panel/toxen3_import_modal.dart";
import "../mobile/mobile_ui_controller.dart";
import "../music_controls/buffering_overlay.dart";
import "../notifications/notify.dart";
import "../sync/sync_notifications_host.dart";
import "../sync/sync_review.dart";
import "../sync_conflicts/sync_conflict_modal.dart";
import "../whats_new/whats_new_modal.dart";
import "file_drop_host.dart";
import "shell_controller.dart";
import "toxen_scope.dart";

/// What the real app's startup hands the shell (`StartupResult`). The
/// parity and shell checks pass none, so nothing starts on its own there.
@immutable
final class ShellStartup {
  /// Creates the startup duties. With [autoplay], a random song starts after
  /// the first frame.
  const ShellStartup({required this.autoplay});

  /// Whether to start a random song once the shell shows: on desktop, when
  /// songs loaded and the library isn't held for the Toxen3 import.
  final bool autoplay;
}

/// Connects the services' events to the UI around [child] (the shell):
/// player, subtitle, storyboard and settings errors become toasts, library
/// loads show their problems (`NTF-07`) and their progress on the loading
/// screen (`NAV-16`).
///
/// With [startup], it also runs the first-frame duties: the notices of the
/// load that ran before the UI, then the Toxen3 import while the library is
/// held for it, or else the autoplay. They run after the first frame, not in
/// `bootstrap`, so their errors reach [Notify] and the import modal has a
/// navigator.
///
/// Sits under the navigator (as the home route's root), so it can open
/// modals.
class ShellEventsHost extends StatefulWidget {
  /// Creates the host for [child].
  const ShellEventsHost({super.key, this.startup, required this.child});

  /// The startup duties, or `null` to run none.
  final ShellStartup? startup;

  /// The shell.
  final Widget child;

  @override
  State<ShellEventsHost> createState() => _ShellEventsHostState();
}

class _ShellEventsHostState extends State<ShellEventsHost> {
  static const _noticeSongsShown = 3;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _serviceSubscriptions = <StreamSubscription<Object?>>[];
  ToxenServices? _services;
  BufferingOverlay? _buffering;
  LibraryLoadReport? _shownReport;
  bool _isShowingLibraryProgress = false;

  @override
  void initState() {
    super.initState();
    SyncReview.open ??= showSyncConflicts;
    _subscriptions
      ..add(Settings.events.saveFailed.listen(Notify.error))
      ..add(SongLibrary.events.loaded.listen(_onLibraryLoaded))
      ..add(SongLibrary.events.imported.listen(_onImported))
      ..add(SyncEngine.events.applied.listen(_onSyncApplied));
    SongLibrary.loadProgress.addListener(_onLoadProgress);
    if (widget.startup != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onFirstFrame());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = ToxenScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    _cancelServiceSubscriptions();
    _serviceSubscriptions.addAll([
      services.player.events.error.listen(Notify.error),
      services.subtitles.events.error.listen(Notify.error),
      services.storyboard.errors.listen(Notify.error),
      services.player.events.started.listen(_sendNowPlaying),
      services.sleepTimer.events.stopped.listen(
        (_) => Notify.log("Sleep timer stopped playback."),
      ),
    ]);
    _buffering?.dispose();
    _buffering = _bufferingOverlay(services.shell);
    services.deepLinks
      ..onFiles = services.platform.openFiles
      ..onPremium = () => _onPremiumLink(services.shell);
  }

  /// `toxen://premium` (`DL-05`): the browser finished a checkout, so the
  /// account is refreshed and Settings opens on the Sync tab, where the
  /// storage and upgrade options are.
  Future<void> _onPremiumLink(ShellController shell) async {
    await Account.refresh();
    if (!mounted) return;
    Settings.set(SettingKeys.settingsTab, "sync");
    // Opens the Settings section, and on the phone layout, where Settings is
    // a list of pages, the Sync page. This host sits above the layout scope;
    // on desktop the page id is never read.
    MobileUiController.of(shell).openSettingsPage("sync");
    shell.reloadSection();
  }

  /// The buffering overlay over the cloud downloads, or `null` while the
  /// cloud storage isn't configured (before `CloudSync.configure`).
  static BufferingOverlay? _bufferingOverlay(ShellController shell) {
    try {
      return BufferingOverlay(
        downloads: StorageSelector.cloud.downloadProgress,
        shell: shell,
      );
    } on StateError {
      return null;
    }
  }

  void _cancelServiceSubscriptions() {
    for (final subscription in _serviceSubscriptions) {
      unawaited(subscription.cancel());
    }
    _serviceSubscriptions.clear();
  }

  @override
  void dispose() {
    SongLibrary.loadProgress.removeListener(_onLoadProgress);
    _services?.deepLinks
      ?..onFiles = null
      ..onPremium = null;
    _cancelServiceSubscriptions();
    _buffering?.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  /// Offers a new import for upload while signed in with auto-sync on
  /// (Toxen3 `SongLibrary` import; `SYNC-04`). Songs that were only local
  /// before stay local until the user uploads them.
  void _onImported(Song song) {
    if (!Account.isLoggedIn || !SyncEngine.summary.autoSync) return;
    SyncEngine.markForUpload(song.uid);
  }

  /// Sends what plays to the friends' presence (`FRN-06`; Toxen3
  /// `MusicPlayerController` `sendNowPlaying`).
  void _sendNowPlaying(Song song) {
    if (!Account.isLoggedIn) return;
    final duration = song.duration;
    _services?.server.socket.sendNowPlaying(
      NowPlaying(
        title: song.title,
        artist: song.artist,
        album: song.album,
        uid: song.uid,
        duration: duration?.inMilliseconds,
      ),
    );
  }

  /// A sync change landed in the song that plays (`SYNC-13`): reloads its
  /// subtitles and storyboard. The background follows by itself, because
  /// the scene keys its images by the song's hash, which the changed info
  /// replaced. Replaced media is never swapped mid-play; it is marked, so a
  /// repeat loads it (`PB-24`).
  void _onSyncApplied(SyncApplied applied) {
    final services = _services;
    if (services == null || services.player.current?.uid != applied.uid) {
      return;
    }
    final song = services.player.current;
    final subtitles = song?.paths.subtitles;
    final storyboard = song?.paths.storyboard;
    bool touched(String? path) => path != null && applied.paths.contains(path);
    final media = song?.paths.media;
    final latestMedia = SongLibrary.getSong(applied.uid)?.paths.media ?? media;
    if (touched(media) || touched(latestMedia) || media != latestMedia) {
      services.player.markMediaChanged(applied.uid);
    }
    if (applied.infoChanged || touched(subtitles)) {
      unawaited(services.subtitles.reload());
    }
    if (applied.infoChanged || touched(storyboard)) {
      unawaited(services.storyboard.reload());
    }
  }

  /// Shows what the startup load reported before the UI listened, then the
  /// Toxen3 import while the library is held for it, or else the autoplay.
  void _onFirstFrame() {
    if (!mounted) return;
    final report = SongLibrary.lastReport;
    if (report != null && !identical(report, _shownReport)) {
      _onLibraryLoaded(report);
    }
    if (Toxen3ImportGate.isHeld) {
      unawaited(showToxen3ImportModal(context).then((_) => _showWhatsNew()));
    } else {
      if (widget.startup?.autoplay ?? false) {
        unawaited(ToxenScope.of(context).player.playRandom());
      }
      unawaited(_showWhatsNew());
    }
    unawaited(_warnIfMemoryOnly());
  }

  /// Warns once that nothing survives a reload when the browser gave no
  /// storage (a private window) and the web app fell back to memory.
  Future<void> _warnIfMemoryOnly() async {
    final info = await ToxenScope.of(context).platform.deviceStorageInfo();
    if (!mounted || !(info?.isMemoryOnly ?? false)) return;
    Notify.error(DeviceStorageInfo.memoryOnlyWarning, expiresIn: null);
  }

  /// Shows What's New when this version's notes haven't been shown
  /// (`NTF-04`). Only the real app's startup does; tools run without one.
  Future<void> _showWhatsNew() async {
    if (!mounted || widget.startup == null) return;
    await showWhatsNewIfNeeded(context);
  }

  /// Mirrors a running library load on the loading screen, and hides it
  /// when the load ends, unless something else took the screen meanwhile.
  void _onLoadProgress() {
    final shell = _services?.shell;
    if (shell == null) return;
    final progress = SongLibrary.loadProgress.value;
    if (progress != null) {
      _isShowingLibraryProgress = true;
      shell.showLibraryProgress(progress.done, progress.total);
    } else if (_isShowingLibraryProgress) {
      _isShowingLibraryProgress = false;
      shell.hideLoading();
    }
  }

  /// Tells the user what a library load couldn't read or save (`NTF-07`).
  void _onLibraryLoaded(LibraryLoadReport report) {
    _shownReport = report;
    final skipped = report.skipped;
    if (skipped.isNotEmpty) {
      final names = skipped
          .take(_noticeSongsShown)
          .map((folder) => folder.folderName)
          .join(", ");
      Notify.warn(
        "${skipped.length} song folders couldn't be read ($names"
        "${skipped.length > _noticeSongsShown ? ", ..." : ""}).",
      );
    }
    if (report.missingMedia.isNotEmpty) {
      Notify.warn(
        "${report.missingMedia.length} songs have no audio file. They are "
        "listed but can't play.",
      );
    }
    if (report.saveFailures.isNotEmpty) {
      Notify.error(
        "${report.saveFailures.length} repaired songs couldn't be saved: "
        "${report.saveFailures.first.reason}",
      );
    }
    final playlistsProblem = report.playlistsProblem;
    if (playlistsProblem != null) Notify.error(playlistsProblem);
  }

  @override
  Widget build(BuildContext context) =>
      SyncNotificationsHost(child: FileDropHost(child: widget.child));
}
