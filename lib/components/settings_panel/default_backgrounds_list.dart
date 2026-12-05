import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_button_group.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/platform/folder_access.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/settings.dart";
import "../../toxen/toxen_exception.dart";
import "../images/folder_file_image.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "setting_actions.dart";

/// The default backgrounds: a shuffle checkbox, buttons to add and clear
/// images, and a wrap of draggable thumbnails (Toxen3 `SettingsPanel.tsx`
/// "Background" tab; SET-29, SET-30).
///
/// Without shuffle only the first image is used, so the others are greyed
/// and the first is tagged "Primary". Drag a thumbnail onto another to move
/// it.
class DefaultBackgroundsList extends StatefulWidget {
  /// Creates the list.
  const DefaultBackgroundsList({super.key});

  @override
  State<DefaultBackgroundsList> createState() => _DefaultBackgroundsListState();
}

class _DefaultBackgroundsListState extends State<DefaultBackgroundsList> {
  /// One folder handle per directory, so a thumbnail's image provider stays
  /// equal between builds and its decoded image is reused.
  final _folders = <String, FolderAccess>{};

  FolderAccess _folderOf(ToxenPlatform platform, String directory) {
    return _folders.putIfAbsent(
      directory,
      () => platform.openFolder(directory, readOnly: true),
    );
  }

  Future<void> _add(ToxenPlatform platform) async {
    try {
      final picked = await platform.pickFiles(
        kind: PickFileKind.images,
        allowMultiple: true,
        title: "Add background(s)",
      );
      if (picked.isEmpty) return;
      // Read after the picker: the list may have changed while it was open.
      final current = Settings.get(SettingKeys.defaultBackgrounds);
      final merged = {...current, ...picked}.toList();
      applySetting(SettingKeys.defaultBackgrounds, merged);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  void _move(List<String> current, int from, int to) {
    if (from == to) return;
    final next = [...current];
    next.insert(to, next.removeAt(from));
    applySetting(SettingKeys.defaultBackgrounds, next);
  }

  void _remove(List<String> current, int index) {
    final next = [...current]..removeAt(index);
    applySetting(SettingKeys.defaultBackgrounds, next);
  }

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) {
        final backgrounds = Settings.get(SettingKeys.defaultBackgrounds);
        final shuffle = Settings.get(SettingKeys.shuffleDefaultBackgrounds);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ToxenCheckbox(
              value: shuffle,
              onChanged: (value) =>
                  applySetting(SettingKeys.shuffleDefaultBackgrounds, value),
              label: "Shuffle default backgrounds",
              help:
                  "If enabled, Toxen will randomly pick one of the "
                  "backgrounds below for songs without their own "
                  "background.",
            ),
            const SizedBox(height: 12),
            ToxenButtonGroup(
              children: [
                ToxenButton(
                  icon: "folder-open",
                  label: "Add background(s)",
                  onPressed: platform.isWeb ? null : () => _add(platform),
                ),
                ToxenButton(
                  icon: "trash",
                  label: "Clear list",
                  onPressed: backgrounds.isEmpty
                      ? null
                      : () => applySetting<List<String>>(
                          SettingKeys.defaultBackgrounds,
                          const [],
                        ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (backgrounds.isEmpty)
              Text(
                "No default backgrounds added yet.",
                style: TextStyle(color: colors.textMuted, fontSize: 14),
              )
            else ...[
              Text(
                "${backgrounds.length} background(s) configured",
                style: TextStyle(color: colors.textPrimary, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < backgrounds.length; i++)
                    _Tile(
                      key: ValueKey("${backgrounds[i]}#$i"),
                      path: backgrounds[i],
                      index: i,
                      folder: _folderOf(platform, p.dirname(backgrounds[i])),
                      muted: !shuffle && i > 0,
                      primary: !shuffle && i == 0,
                      isMobile: platform.isMobile,
                      onMove: (from) => _move(backgrounds, from, i),
                      onRemove: () => _remove(backgrounds, i),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One thumbnail: draggable, a drop target, with a remove button.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.path,
    required this.index,
    required this.folder,
    required this.muted,
    required this.primary,
    required this.isMobile,
    required this.onMove,
    required this.onRemove,
  });

  final String path;
  final int index;
  final FolderAccess folder;

  /// Whether the tile is greyed because it won't be used.
  final bool muted;

  /// Whether the tile is the one background used without shuffle.
  final bool primary;

  /// Whether dragging starts with a long press, so scrolling still works.
  final bool isMobile;

  /// Called with the index of the tile dropped onto this one.
  final ValueChanged<int> onMove;
  final VoidCallback onRemove;

  static const _size = Size(120, 80);
  static const _dragSize = Size(160, 106);
  static const _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  Widget _thumbnail(BuildContext context, Size size) {
    final colors = context.toxenColors;
    return SizedBox.fromSize(
      size: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: colors.primaryBg),
        child: Image(
          // Decoded at the tile's size, not the full picture's.
          image: ResizeImage(
            FolderFileImage(folder, p.basename(path)),
            width: (size.width * MediaQuery.devicePixelRatioOf(context)).ceil(),
          ),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) =>
              Center(child: ToxenIcon("photo", color: colors.textMuted)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tile = Tooltip(
      message: path,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
        child: SizedBox.fromSize(
          size: _size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: muted ? 0.6 : 1,
                child: ColorFiltered(
                  colorFilter: muted
                      ? _greyscale
                      : const ColorFilter.mode(
                          Color(0x00000000),
                          BlendMode.dst,
                        ),
                  child: _thumbnail(context, _size),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: ToxenIconButton(
                  icon: "x",
                  size: 22,
                  iconSize: 14,
                  tooltip: "Remove",
                  onPressed: onRemove,
                ),
              ),
              if (primary)
                const Positioned(left: 4, top: 4, child: ToxenBadge("Primary")),
            ],
          ),
        ),
      ),
    );
    final feedback = Material(
      color: const Color(0x00000000),
      elevation: 8,
      borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
      clipBehavior: Clip.antiAlias,
      child: _thumbnail(context, _dragSize),
    );
    final placeholder = Opacity(opacity: 0.3, child: tile);
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != index,
      onAcceptWithDetails: (details) => onMove(details.data),
      builder: (context, candidates, rejected) {
        final highlighted = candidates.isNotEmpty;
        final child = DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
            border: highlighted
                ? Border.all(color: context.toxenColors.accentColor, width: 2)
                : null,
          ),
          child: tile,
        );
        if (isMobile) {
          return LongPressDraggable<int>(
            data: index,
            feedback: feedback,
            childWhenDragging: placeholder,
            child: child,
          );
        }
        return Draggable<int>(
          data: index,
          feedback: feedback,
          childWhenDragging: placeholder,
          child: child,
        );
      },
    );
  }
}
