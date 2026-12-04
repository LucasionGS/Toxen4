import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/audio/audio_engine.dart";
import "../../toxen/platform/audio_file_picker.dart";
import "../../visualizers/visualizer_input.dart";
import "../../visualizers/visualizer_view.dart";
import "frame_stats.dart";
import "player_controller.dart";

/// Phase 2 development screen: opens a file, plays it, and shows the
/// visualizer with the controls and frame timings on top.
class PlayerScreen extends StatefulWidget {
  /// Creates a screen that plays through [engine] and opens files with
  /// [filePicker].
  ///
  /// [autoplayPath] is a file to play on start. [diagnostics] is a line of
  /// startup results shown under the title.
  const PlayerScreen({
    super.key,
    required this.engine,
    required this.filePicker,
    this.autoplayPath,
    this.diagnostics,
  });

  /// The engine that plays the tracks.
  final AudioEngine engine;

  /// Opens the file dialog.
  final AudioFilePicker filePicker;

  /// File to play when the screen opens, or `null`.
  final String? autoplayPath;

  /// Startup results to show, or `null`.
  final String? diagnostics;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const _styles = {
    "bottom": "Bottom",
    "circle": "Circle",
    "waveform": "Waveform",
  };

  late final PlayerController _controller;
  bool _showStats = true;
  Duration? _dragPosition;

  @override
  void initState() {
    super.initState();
    _controller = PlayerController(
      widget.engine,
      widget.filePicker,
      autoplayPath: widget.autoplayPath,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: ToxenColors.background,
          body: Stack(
            children: [
              Positioned.fill(
                child: VisualizerView(
                  input: _controller.input,
                  settings: _controller.settings,
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _buildTopBar(context),
                    const Spacer(),
                    _buildControls(context),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final error = _controller.error;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _controller.pickFile,
                      icon: const Icon(Icons.folder_open),
                      label: const Text("Open file"),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _controller.trackName ?? "No file open",
                        key: const ValueKey("track-name"),
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error,
                      style: textTheme.bodyMedium?.copyWith(
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                if (widget.diagnostics != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      widget.diagnostics!,
                      style: textTheme.bodySmall?.copyWith(
                        color: Colors.white54,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_showStats)
            _FrameStatsOverlay(snapshot: _controller.frameStats.snapshot),
        ],
      ),
    );
  }

  Widget _buildControls(BuildContext context) {
    final settings = _controller.settings;
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ToxenColors.background.withAlpha(204),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSeekRow(),
          Row(
            children: [
              IconButton.filled(
                key: const ValueKey("play-pause"),
                onPressed: _controller.hasTrack ? _controller.togglePlay : null,
                icon: Icon(
                  _controller.isPlaying ? Icons.pause : Icons.play_arrow,
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.volume_up, size: 20),
              SizedBox(
                width: 160,
                child: Slider(
                  value: _controller.volume,
                  onChanged: _controller.setVolume,
                ),
              ),
              const Spacer(),
              DropdownButton<String>(
                value: settings.styleId,
                underline: const SizedBox.shrink(),
                items: [
                  for (final entry in _styles.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  _controller.updateSettings(settings.copyWith(styleId: value));
                },
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text("Rainbow"),
                selected: settings.isRainbow,
                onSelected: (value) => _controller.updateSettings(
                  settings.copyWith(isRainbow: value),
                ),
              ),
              FilterChip(
                label: const Text("Glow"),
                selected: settings.isGlow,
                onSelected: (value) => _controller.updateSettings(
                  settings.copyWith(isGlow: value),
                ),
              ),
              FilterChip(
                label: const Text("B-01 volume bars"),
                selected:
                    settings.barHeightMode == BarHeightMode.volumeCompensated,
                onSelected: (value) => _controller.updateSettings(
                  settings.copyWith(
                    barHeightMode: value
                        ? BarHeightMode.volumeCompensated
                        : BarHeightMode.toxen3,
                  ),
                ),
              ),
              FilterChip(
                label: const Text("Frame stats"),
                selected: _showStats,
                onSelected: (value) => setState(() => _showStats = value),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSeekRow() {
    final duration = _controller.duration;
    return ValueListenableBuilder<Duration>(
      valueListenable: _controller.position,
      builder: (context, position, _) {
        final shown = _dragPosition ?? position;
        final total = duration.inMilliseconds.toDouble();
        return Row(
          children: [
            SizedBox(width: 48, child: Text(_formatTime(shown))),
            Expanded(
              child: Slider(
                key: const ValueKey("seek"),
                value: total <= 0
                    ? 0
                    : shown.inMilliseconds
                          .clamp(0, duration.inMilliseconds)
                          .toDouble(),
                max: total <= 0 ? 1 : total,
                onChanged: _controller.hasTrack
                    ? (value) => setState(
                        () => _dragPosition = Duration(
                          milliseconds: value.round(),
                        ),
                      )
                    : null,
                onChangeEnd: (value) {
                  setState(() => _dragPosition = null);
                  _controller.seekTo(Duration(milliseconds: value.round()));
                },
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(_formatTime(duration), textAlign: TextAlign.end),
            ),
          ],
        );
      },
    );
  }

  static String _formatTime(Duration value) {
    final seconds = value.inSeconds;
    return "${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")}";
  }
}

class _FrameStatsOverlay extends StatelessWidget {
  const _FrameStatsOverlay({required this.snapshot});

  final ValueListenable<FrameStatsSnapshot> snapshot;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<FrameStatsSnapshot>(
      valueListenable: snapshot,
      builder: (context, stats, _) {
        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            "${stats.fps.toStringAsFixed(0)} fps\n"
            "build  ${stats.buildAvgMs.toStringAsFixed(1)} avg  "
            "${stats.buildP90Ms.toStringAsFixed(1)} p90 ms\n"
            "raster ${stats.rasterAvgMs.toStringAsFixed(1)} avg  "
            "${stats.rasterP90Ms.toStringAsFixed(1)} p90 ms",
            key: const ValueKey("frame-stats"),
            style: const TextStyle(
              fontFamily: "monospace",
              fontSize: 12,
              color: ToxenColors.accent,
            ),
          ),
        );
      },
    );
  }
}
