import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_field.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_select.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "background_file_source.dart";

/// A select over the images in a folder, with a preview of the chosen one,
/// a thumbnail on every row, "Browse for new background..." and a menu to
/// delete an image (Toxen3 `BackgroundFileSelector`, design §4.10; ED-05).
///
/// Edit Song uses it for the background and the rainfall image, the theme
/// editor for the theme images. The folder is a [BackgroundFileSource];
/// Browse copies the picked file into it and chooses it.
class BackgroundFileSelector extends StatefulWidget {
  /// Creates a selector over [source] showing [value].
  const BackgroundFileSelector({
    super.key,
    required this.source,
    required this.value,
    required this.onChanged,
    this.label = "Background file",
    this.description,
    this.enabled = true,
  });

  /// The folder to choose from.
  final BackgroundFileSource source;

  /// The chosen file, or null for none.
  final String? value;

  /// Called with the chosen file, null when "No background" is chosen or the
  /// chosen file was deleted.
  final ValueChanged<String?> onChanged;

  /// Label above the selector.
  final String label;

  /// Help line under the selector.
  final String? description;

  /// Whether the selector reacts to input.
  final bool enabled;

  @override
  State<BackgroundFileSelector> createState() => _BackgroundFileSelectorState();
}

class _BackgroundFileSelectorState extends State<BackgroundFileSelector> {
  static const _none = "<Empty>";
  static const _browse = "<Browse>";

  List<String>? _files;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  @override
  void didUpdateWidget(BackgroundFileSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source.identity != oldWidget.source.identity) {
      unawaited(_reload());
    }
  }

  Future<void> _reload() async {
    List<String> files;
    try {
      files = await widget.source.listImages();
    } on ToxenException catch (error) {
      Notify.error(error.message);
      files = const [];
    }
    if (mounted) setState(() => _files = files);
  }

  Future<void> _onChosen(String chosen) async {
    if (chosen == _browse) return _browseForFile();
    widget.onChanged(chosen == _none ? null : chosen);
  }

  Future<void> _browseForFile() async {
    final platform = ToxenScope.of(context).platform;
    try {
      final picked = await platform.pickFileData(
        kind: PickFileKind.images,
        title: "Select Background Image",
      );
      if (picked.isEmpty) return;
      final name = await widget.source.addFile(picked.first);
      Notify.log("Background image added: $name");
      await _reload();
      widget.onChanged(name);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  Future<void> _delete(String file) async {
    final confirmed = await confirmToxen(
      context,
      title: "Delete background image",
      message:
          "Are you sure you want to delete \"$file\"? This action cannot be "
          "undone. The image file will be permanently removed.",
      confirmLabel: "Delete image",
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.source.deleteFile(file);
      Notify.log("Background image deleted: $file");
      await _reload();
      if (widget.value == file) widget.onChanged(null);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    final source = widget.source;
    final value = widget.value == null || widget.value!.isEmpty
        ? _none
        : widget.value!;
    final listed = files ?? const <String>[];
    return ToxenField(
      label: widget.label,
      description: widget.description,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          _Preview(
            size: 60,
            radius: 8,
            borderWidth: 2,
            image: value == _none ? null : source.previewOf(value),
            isEmpty: value == _none,
          ),
          Expanded(
            child: ToxenSelect<String>(
              enabled: widget.enabled && files != null,
              hint: "Loading…",
              maxMenuHeight: 300,
              leading: _Preview(
                size: 24,
                radius: 6,
                borderWidth: 1,
                image: value == _none ? null : source.previewOf(value),
                isEmpty: value == _none,
              ),
              options: files == null
                  ? const []
                  : [
                      ToxenSelectOption(
                        value: _none,
                        label: "No background",
                        rowBuilder: (context) =>
                            const _Row(title: "No background", isEmpty: true),
                      ),
                      for (final file in listed)
                        ToxenSelectOption(
                          value: file,
                          label: file,
                          rowBuilder: (context) => _Row(
                            title: file,
                            subtitle: "Image file",
                            image: source.previewOf(file),
                            onDelete: source.canDelete
                                ? () => unawaited(_delete(file))
                                : null,
                          ),
                        ),
                      if (value != _none && !listed.contains(value))
                        ToxenSelectOption(
                          value: value,
                          label: value,
                          rowBuilder: (context) =>
                              _Row(title: value, subtitle: "File not found"),
                        ),
                      if (source.canAdd)
                        ToxenSelectOption(
                          value: _browse,
                          label: "Browse for new background...",
                          rowBuilder: (context) => const _Row(
                            title: "Browse for new background...",
                            subtitle: "Select from file system",
                            isBrowse: true,
                          ),
                        ),
                    ],
              value: files == null ? null : value,
              onChanged: (chosen) => unawaited(_onChosen(chosen)),
            ),
          ),
        ],
      ),
    );
  }
}

/// A square thumbnail of an image, or an icon where there is none.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.size,
    required this.radius,
    required this.borderWidth,
    this.image,
    this.isEmpty = false,
    this.isBrowse = false,
  });

  final double size;
  final double radius;
  final double borderWidth;
  final ImageProvider? image;
  final bool isEmpty;
  final bool isBrowse;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final icon = ToxenIcon(
      isBrowse
          ? "folder-open"
          : isEmpty
          ? "x"
          : "photo",
      size: size > 30 ? 24 : 16,
      color: isBrowse ? colors.accentColor : colors.textMuted,
    );
    final picture = image;
    final shape = BorderRadius.circular(radius);
    return CustomPaint(
      foregroundPainter: isEmpty && size > 30
          ? _DashedBorderPainter(
              color: colors.borderSecondary,
              radius: radius,
              width: borderWidth,
            )
          : null,
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isBrowse
              ? colors.accentColorDim
              : isEmpty && size > 30
              ? colors.surfaceBgHover
              : colors.surfaceBg,
          borderRadius: shape,
          border: isEmpty && size > 30
              ? null
              : Border.all(
                  color: isBrowse ? colors.accentColor : colors.borderSecondary,
                  width: borderWidth,
                ),
        ),
        child: picture == null
            ? icon
            : Image(
                image: picture,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => icon,
              ),
      ),
    );
  }
}

/// One row of the open list: thumbnail, name, a caption and the "…" menu of
/// an image.
class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    this.subtitle,
    this.image,
    this.isEmpty = false,
    this.isBrowse = false,
    this.onDelete,
  });

  final String title;
  final String? subtitle;
  final ImageProvider? image;
  final bool isEmpty;
  final bool isBrowse;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final caption = subtitle;
    final onDelete = this.onDelete;
    return Row(
      spacing: 12,
      children: [
        _Preview(
          size: 40,
          radius: 6,
          borderWidth: 1,
          image: image,
          isEmpty: isEmpty,
          isBrowse: isBrowse,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: isBrowse ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (caption != null)
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
            ],
          ),
        ),
        if (onDelete != null)
          ToxenIconButton(
            icon: "trash",
            tooltip: "Delete image",
            size: 28,
            iconSize: 14,
            subtle: true,
            danger: true,
            onPressed: () {
              MenuController.maybeOf(context)?.close();
              onDelete();
            },
          ),
      ],
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.width,
  });

  final Color color;
  final double radius;
  final double width;

  static const _dash = 5.0;
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(width / 2),
      );
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += _dash + _gap) {
        canvas.drawPath(metric.extractPath(at, at + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.width != width;
}
