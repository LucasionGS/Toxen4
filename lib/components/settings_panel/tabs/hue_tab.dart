import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_alert.dart";
import "../../../theme/kit/toxen_badge.dart";
import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_select.dart";
import "../../../theme/kit/toxen_slider.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_text_styles.dart";
import "../../../toxen/integrations/hue/hue_api.dart";
import "../../../toxen/integrations/hue/hue_manager.dart";
import "../../../toxen/settings.dart";
import "../../../toxen/toxen_exception.dart";
import "../../notifications/notify.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Hue (Toxen3 `HueSettings.tsx`; `HUE-01` to `HUE-03`,
/// `HUE-11`, `HUE-12`): pairing with a bridge, the entertainment area and the
/// sync options.
///
/// Reaches Hue through `HueManager.instance`; where there is none (the
/// web) the tab says why instead.
class HueTab extends StatefulWidget {
  /// Creates the widget.
  const HueTab({super.key});

  /// Registration attempts while waiting for the link button.
  static const registerAttempts = 15;

  /// Time between two registration attempts.
  static const registerInterval = Duration(seconds: 2);

  @override
  State<HueTab> createState() => _HueTabState();
}

class _HueTabState extends State<HueTab> {
  late final _ipController = TextEditingController(
    text: Settings.get(SettingKeys.hueBridgeIp) ?? "",
  );
  List<HueBridgeDevice>? _bridges;
  bool _discovering = false;
  String? _registeringIp;
  int _registerAttempt = 0;
  List<HueEntertainmentArea>? _areas;
  bool _busy = false;
  String? _diagnosticsReport;
  String? _error;

  HueManager? get _hue => HueManager.instance;

  bool get _isRegistered =>
      (Settings.get(SettingKeys.hueUsername) ?? "").isNotEmpty &&
      (Settings.get(SettingKeys.hueClientkey) ?? "").isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hue != null && _isRegistered) unawaited(_fetchAreas());
  }

  @override
  void dispose() {
    _ipController.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  static String _messageOf(Object error) =>
      error is ToxenException ? error.message : "$error";

  Future<void> _fetchAreas() async {
    final hue = _hue;
    if (hue == null) return;
    try {
      _update(() => _error = null);
      final areas = await hue.entertainmentAreas();
      _update(() => _areas = areas);
    } on Object catch (error) {
      _update(() => _error = _messageOf(error));
    }
  }

  Future<void> _discover() async {
    final hue = _hue;
    if (hue == null) return;
    _update(() {
      _discovering = true;
      _error = null;
    });
    try {
      final bridges = await hue.discoverBridges();
      _update(() => _bridges = bridges);
    } on Object catch (error) {
      _update(() {
        _bridges = const [];
        _error =
            "Bridge discovery failed (${_messageOf(error)}). If your network "
            "blocks it, enter the bridge IP manually.";
      });
    } finally {
      _update(() => _discovering = false);
    }
  }

  void _saveIp() {
    final ip = _ipController.text.trim();
    if (ip.isNotEmpty && ip != Settings.get(SettingKeys.hueBridgeIp)) {
      applySetting<String?>(SettingKeys.hueBridgeIp, ip);
    }
  }

  /// Press-the-link-button pairing: retries until the button is pressed.
  Future<void> _register(String ip, {String? bridgeId}) async {
    final hue = _hue;
    if (hue == null) return;
    if (ip.isEmpty) {
      _update(() => _error = "Enter or discover a bridge IP first.");
      return;
    }
    _update(() {
      _registeringIp = ip;
      _error = null;
    });
    final prompt = Notify.log(
      "Press the link button on your Hue bridge…",
      expiresIn: HueTab.registerInterval * HueTab.registerAttempts,
    );
    try {
      for (var attempt = 1; attempt <= HueTab.registerAttempts; attempt++) {
        _update(() => _registerAttempt = attempt);
        try {
          final credentials = await hue.registerBridge(ip);
          Settings.set<String?>(SettingKeys.hueBridgeIp, ip);
          Settings.set<String?>(
            SettingKeys.hueBridgeId,
            bridgeId ?? Settings.get(SettingKeys.hueBridgeId) ?? "",
          );
          Settings.set<String?>(SettingKeys.hueUsername, credentials.username);
          Settings.set<String?>(
            SettingKeys.hueClientkey,
            credentials.clientkey,
          );
          await commitSettings();
          _ipController.text = ip;
          Notify.log(
            "Hue bridge registered!",
            expiresIn: const Duration(seconds: 3),
          );
          unawaited(_fetchAreas());
          return;
        } on HueLinkButtonException {
          // The expected wait state; anything else ends the loop
          await Future<void>.delayed(HueTab.registerInterval);
        }
      }
      _update(
        () => _error = "The link button was not pressed in time. Try again.",
      );
    } on Object catch (error) {
      _update(() => _error = "Registration failed: ${_messageOf(error)}");
    } finally {
      prompt.close();
      _update(() {
        _registeringIp = null;
        _registerAttempt = 0;
      });
    }
  }

  Future<void> _identify() async {
    final hue = _hue;
    if (hue == null) return;
    _update(() {
      _busy = true;
      _error = null;
    });
    try {
      await hue.identify();
    } on Object catch (error) {
      _update(() => _error = _messageOf(error));
    } finally {
      _update(() => _busy = false);
    }
  }

  Future<void> _runDiagnostics() async {
    final hue = _hue;
    if (hue == null) return;
    _update(() {
      _busy = true;
      _diagnosticsReport = null;
    });
    try {
      final report = await hue.runDiagnostics();
      _update(() => _diagnosticsReport = report);
    } finally {
      _update(() => _busy = false);
    }
  }

  String _registerLabel(String ip) =>
      "Registering… ($_registerAttempt/${HueTab.registerAttempts})";

  @override
  Widget build(BuildContext context) {
    final hue = _hue;
    if (hue == null) {
      return const SettingsPage(
        title: "Philips Hue",
        children: [
          ToxenAlert(
            message:
                "Philips Hue light sync needs the desktop app. Browsers can't "
                "open the UDP stream the Hue Entertainment API uses.",
          ),
        ],
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([Settings.listenable, hue]),
      builder: (context, child) => _buildPage(context, hue),
    );
  }

  Widget _buildPage(BuildContext context, HueManager hue) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final registered = _isRegistered;
    final registering = _registeringIp != null;
    final statusColor = switch (hue.status) {
      HueStatus.disabled || HueStatus.unconfigured => colors.textMuted,
      HueStatus.connecting => colors.warningColor,
      HueStatus.connected => colors.infoColor,
      HueStatus.streaming => colors.successColor,
      HueStatus.error => colors.errorColor,
    };
    final lastError = hue.lastError;
    final bridges = _bridges;
    final areas = _areas;
    final areaId = Settings.get(SettingKeys.hueEntertainmentAreaId);
    final manualIp = _ipController.text.trim();
    final registeringManual =
        registering &&
        !(bridges?.any(
              (bridge) => bridge.internalIpAddress == _registeringIp,
            ) ??
            false);

    return SettingsPage(
      title: "Philips Hue",
      children: [
        ToxenCheckbox(
          value: Settings.get(SettingKeys.hueEnabled),
          onChanged: (value) => applySetting(SettingKeys.hueEnabled, value),
          label: "Enable Hue light sync",
          help:
              "Streams your music to a Hue entertainment area in real time "
              "using the low-latency Hue Entertainment API. Lights follow the "
              "visualizer color and pulse with the audio, and storyboards can "
              "script them per song.",
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ToxenBadge(hue.status.label, color: statusColor),
            if (hue.status == HueStatus.error && lastError != null)
              Text(
                lastError,
                style: text.help.copyWith(color: colors.errorColor),
              ),
          ],
        ),

        // Bridge
        Text("Bridge", style: text.h3),
        if (registered)
          Text.rich(
            TextSpan(
              style: text.body,
              children: [
                const TextSpan(text: "Registered with bridge at "),
                TextSpan(
                  text: Settings.get(SettingKeys.hueBridgeIp) ?? "",
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Focus(
                onFocusChange: (focused) {
                  if (!focused) _saveIp();
                },
                child: ToxenTextInput(
                  controller: _ipController,
                  label: "Bridge IP",
                  hint: "e.g. 192.168.1.100",
                  onChanged: (_) => _update(() {}),
                  onSubmitted: (_) => _saveIp(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: _discovering ? "Discovering…" : "Discover",
              icon: "search",
              onPressed: _discovering || registering ? null : _discover,
            ),
          ],
        ),
        Text(
          "Enter your bridge's IP manually, or discover bridges on your "
          "network automatically.",
          style: text.help,
        ),
        if (bridges != null && bridges.isEmpty && _error == null)
          Text("No bridges found on the network.", style: text.body),
        if (bridges != null)
          for (final bridge in bridges)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bridge.internalIpAddress,
                        style: text.body.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(bridge.id, style: text.help),
                    ],
                  ),
                ),
                ToxenButton(
                  label: _registeringIp == bridge.internalIpAddress
                      ? _registerLabel(bridge.internalIpAddress)
                      : "Register",
                  compact: true,
                  onPressed: registering
                      ? null
                      : () => _register(
                          bridge.internalIpAddress,
                          bridgeId: bridge.id,
                        ),
                ),
              ],
            ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ToxenButton(
              label: registeringManual
                  ? _registerLabel(manualIp)
                  : (registered ? "Re-register" : "Register"),
              onPressed: registering || manualIp.isEmpty
                  ? null
                  : () => _register(manualIp),
            ),
            const SizedBox(height: 4),
            Text(
              "Press the link button on the bridge, then click Register.",
              style: text.help,
            ),
          ],
        ),

        if (registered) ...[
          // Entertainment area
          Text("Entertainment area", style: text.h3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: ToxenSelect<String>(
                  label: "Area",
                  hint: areas == null
                      ? "Loading…"
                      : (areas.isEmpty
                            ? "No areas found, create one in the Hue app"
                            : "Select an area"),
                  options: [
                    for (final area in areas ?? const <HueEntertainmentArea>[])
                      ToxenSelectOption(
                        value: area.id,
                        label:
                            "${area.name} (${area.channels.length} channels)",
                      ),
                  ],
                  value: (areas?.any((area) => area.id == areaId) ?? false)
                      ? areaId
                      : null,
                  onChanged: (value) => applySetting<String?>(
                    SettingKeys.hueEntertainmentAreaId,
                    value,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ToxenButton(
                label: "Refresh",
                icon: "refresh",
                variant: ToxenButtonVariant.light,
                onPressed: _fetchAreas,
              ),
              const SizedBox(width: 8),
              ToxenButton(
                label: "Identify",
                icon: "bulb",
                onPressed: _busy ? null : _identify,
              ),
            ],
          ),
          Text(
            "The entertainment area Toxen streams to, set up in the official "
            "Hue app. Identify blinks every light in the area so you can "
            "verify the selection.",
            style: text.help,
          ),

          // Sync
          Text("Sync", style: text.h3),
          ToxenSlider(
            title: "Brightness",
            description:
                "Master brightness for the lights. Also adjustable with "
                "Ctrl+Shift+↑ / Ctrl+Shift+↓.",
            value: Settings.get(SettingKeys.hueBrightness).clamp(0, 100),
            min: 0,
            max: 100,
            divisions: 100,
            label: ToxenSliderLabels.percent,
            onChanged: (value) => previewSetting(
              SettingKeys.hueBrightness,
              value.roundToDouble(),
            ),
            onChangeEnd: (value) => commitSettings(),
          ),
          ToxenSelect<String>(
            label: "Sync mode",
            description:
                "Spectrum mode maps lights by their position in the "
                "entertainment area: leftmost lights react to bass, middle to "
                "mids, rightmost to treble.",
            options: const [
              ToxenSelectOption(
                value: "uniform",
                label: "Uniform: all lights follow the music together",
              ),
              ToxenSelectOption(
                value: "spectrum",
                label: "Spectrum: bass, mids and treble across the room",
              ),
            ],
            value: Settings.get(SettingKeys.hueSyncMode),
            onChanged: (value) => applySetting(SettingKeys.hueSyncMode, value),
          ),
          ToxenSlider(
            title: "Sync intensity",
            description: "How strongly the lights react to the audio.",
            value: Settings.get(SettingKeys.hueSyncIntensity).clamp(0.1, 2),
            min: 0.1,
            max: 2,
            divisions: 19,
            label: ToxenSliderLabels.multiplier,
            onChanged: (value) => previewSetting(
              SettingKeys.hueSyncIntensity,
              (value * 10).roundToDouble() / 10,
            ),
            onChangeEnd: (value) => commitSettings(),
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.hueRainbowSpread),
            onChanged: (value) =>
                applySetting(SettingKeys.hueRainbowSpread, value),
            label: "Rainbow spread across lights",
            help:
                "When the visualizer's rainbow mode is active, each light "
                "takes its own part of the color wheel, spread across the "
                "room by light position, all cycling at the visualizer's "
                "pace. When off, all lights share one color and cycle "
                "through the wheel together.",
          ),
          if (Settings.get(SettingKeys.showAdvancedSettings)) ...[
            ToxenSlider(
              title: "Update rate (Hz)",
              description:
                  "How many light updates are streamed per second. 50 is "
                  "recommended; lower it if your network struggles.",
              value: Settings.get(SettingKeys.hueUpdateRate).clamp(10, 60),
              min: 10,
              max: 60,
              divisions: 50,
              onChanged: (value) => previewSetting(
                SettingKeys.hueUpdateRate,
                value.roundToDouble(),
              ),
              onChangeEnd: (value) => commitSettings(),
            ),

            // Diagnostics
            Text("Diagnostics", style: text.h3),
            ToxenCheckbox(
              value: Settings.get(SettingKeys.hueDebug),
              onChanged: (value) => applySetting(SettingKeys.hueDebug, value),
              label: "Verbose Hue logging",
              help:
                  "Logs connection and DTLS handshake detail to the "
                  "developer console. Takes effect on the next connect.",
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ToxenButton(
                  label: _busy ? "Running…" : "Run diagnostics",
                  onPressed: _busy ? null : _runDiagnostics,
                ),
                const SizedBox(height: 4),
                Text(
                  "Tests the bridge connection, firmware, and streaming "
                  "handshake, then restores the previous state.",
                  style: text.help,
                ),
              ],
            ),
            if (_diagnosticsReport case final report?)
              ToxenAlert(
                title: "Diagnostics report",
                child: SelectableText(report, style: text.code),
              ),
          ],
        ],
        if (_error case final error?)
          ToxenAlert(kind: ToxenAlertKind.error, message: error),
      ],
    );
  }
}
