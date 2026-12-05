import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// How much of the browser's storage the songs use, and whether the browser
/// may clear them (`WEB-05`; Toxen3 `Sync/DeviceStorage.tsx`).
///
/// Shows nothing when the platform doesn't track storage, so it is safe to
/// place anywhere.
class DeviceStorageSection extends StatefulWidget {
  /// Creates the section. It reads the numbers from [platform] and again
  /// whenever [songCount] changes, because an import changes them.
  const DeviceStorageSection({
    super.key,
    required this.platform,
    required this.songCount,
  });

  /// Where the storage numbers come from.
  final ToxenPlatform platform;

  /// How many songs the library holds.
  final int songCount;

  @override
  State<DeviceStorageSection> createState() => _DeviceStorageSectionState();
}

class _DeviceStorageSectionState extends State<DeviceStorageSection> {
  /// Use of storage above which the bar turns to the warning colour.
  static const _warnShare = 0.9;

  DeviceStorageInfo? _info;
  bool _isAsking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(DeviceStorageSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.songCount != widget.songCount) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      final info = await widget.platform.deviceStorageInfo();
      if (mounted) setState(() => _info = info);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  Future<void> _keep() async {
    setState(() => _isAsking = true);
    try {
      final isPersistent = await widget.platform.requestPersistentStorage();
      if (!isPersistent) {
        Notify.warn(
          "The browser said no. On iPhone and iPad, add Toxen to your home "
          "screen and try again.",
          expiresIn: const Duration(seconds: 6),
        );
      }
      await _refresh();
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isAsking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null) return const SizedBox.shrink();
    final text = context.toxenText;
    final colors = context.toxenColors;
    final used = info.usedBytes;
    final quota = info.quotaBytes;
    final songs = widget.songCount;
    if (info.isMemoryOnly) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Device storage", style: text.h3),
          const SizedBox(height: 12),
          const ToxenAlert(
            kind: ToxenAlertKind.error,
            title: "Nothing is saved",
            message: DeviceStorageInfo.memoryOnlyWarning,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("Device storage", style: text.h3),
        const SizedBox(height: 12),
        Text(
          "${songs == 1 ? "1 song is" : "$songs songs are"} kept on this "
          "device and play offline.",
          style: text.paragraph,
        ),
        if (used != null && quota != null && quota > 0) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
            child: LinearProgressIndicator(
              value: (used / quota).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: colors.surfaceBgActive,
              color: used / quota >= _warnShare
                  ? colors.warningColor
                  : colors.accentColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "${_formatBytes(used)} used of ${_formatBytes(quota)} the "
            "browser allows",
            style: text.help,
          ),
        ],
        const SizedBox(height: 12),
        if (info.isPersistent)
          const ToxenAlert(
            kind: ToxenAlertKind.success,
            message:
                "The browser keeps these songs until you clear Toxen's site "
                "data.",
          )
        else
          ToxenAlert(
            kind: ToxenAlertKind.warning,
            title: "The browser may clear your songs",
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "It can remove songs when space runs low or Toxen isn't "
                  "used for a while. On iPhone and iPad, add Toxen to your "
                  "home screen.",
                  style: text.paragraph,
                ),
                const SizedBox(height: 8),
                ToxenButton(
                  icon: "shield-check",
                  label: "Keep my songs",
                  onPressed: _isAsking ? null : () => unawaited(_keep()),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// `1.5 GB`, `320 MB`, `12 KB`.
  static String _formatBytes(int bytes) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final digits = unit == 0 || value >= 100 ? 0 : 1;
    return "${value.toStringAsFixed(digits)} ${units[unit]}";
  }
}
