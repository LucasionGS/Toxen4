import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_select.dart";
import "../../toxen/song.dart";

/// A select over the files of a song's folder that [accepts] (the media
/// files, the subtitle files…), as Toxen3's `SelectAsync`.
class SongFileSelect extends StatefulWidget {
  /// Creates a select of the files of [song].
  const SongFileSelect({
    super.key,
    required this.song,
    required this.label,
    required this.accepts,
    required this.value,
    required this.onChanged,
    this.icon,
    this.description,
    this.allowEmpty = false,
  });

  /// The song whose folder is listed.
  final Song song;

  /// Label above the select.
  final String label;

  /// Whether a file, by its path relative to the song folder, is a choice.
  final bool Function(String relPath) accepts;

  /// The chosen file, or null for none.
  final String? value;

  /// Called with the chosen file, null for `<Empty>`.
  final ValueChanged<String?> onChanged;

  /// Tabler icon name before the chosen text.
  final String? icon;

  /// Help line under the select.
  final String? description;

  /// Whether `<Empty>` (no file) is a choice.
  final bool allowEmpty;

  @override
  State<SongFileSelect> createState() => _SongFileSelectState();
}

class _SongFileSelectState extends State<SongFileSelect> {
  static const _empty = "<Empty>";

  List<String>? _files;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final song = widget.song;
    final entries = await song.storage?.list(song) ?? const [];
    final files = [
      for (final entry in entries)
        if (widget.accepts(entry.relPath)) entry.relPath,
    ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (mounted) setState(() => _files = files);
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    final value = widget.value;
    final iconName = widget.icon;
    return ToxenSelect<String>(
      label: widget.label,
      description: widget.description,
      hint: files == null ? "Loading…" : null,
      leading: iconName == null ? null : ToxenIcon(iconName, size: 16),
      enabled: files != null,
      options: [
        if (widget.allowEmpty)
          const ToxenSelectOption(value: _empty, label: "<Empty>"),
        for (final file in files ?? const <String>[])
          ToxenSelectOption(value: file, label: file),
        if (value != null && value.isNotEmpty && !(files ?? []).contains(value))
          ToxenSelectOption(value: value, label: value),
      ],
      value: files == null
          ? null
          : (value == null || value.isEmpty ? _empty : value),
      onChanged: (chosen) => widget.onChanged(chosen == _empty ? null : chosen),
    );
  }
}
