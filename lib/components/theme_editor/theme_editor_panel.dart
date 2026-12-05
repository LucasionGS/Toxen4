import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/expandable.dart";
import "../../theme/kit/section_group.dart";
import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_color_input.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/settings.dart";
import "../../toxen/theme/theme_model.dart";
import "../../toxen/theme/theme_style_template.dart";
import "../../toxen/theme/themes.dart";
import "../../toxen/toxen_exception.dart";
import "../edit_song/background_file_selector.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "theme_image_source.dart";

/// The hidden Theme Editor section with live preview (Toxen3
/// `ThemeEditorPanel.tsx`; THM-04).
///
/// Edits a copy of the selected theme, or a new one when none is selected.
/// Every change is shown at once through `Themes.setPreview`; Save & Apply
/// writes the theme to Toxen4's own themes folder, makes it the active theme
/// and leaves the editor mode, Cancel drops the preview.
///
/// Left out: Toxen3's Custom CSS group. Toxen4 themes are colours and two
/// images only (PLAN §2.8); old `customCSS` is mapped to colours when a theme
/// is read.
///
/// Reads services with `ToxenScope.of(context)`.
class ThemeEditorPanel extends StatefulWidget {
  /// Creates the widget.
  const ThemeEditorPanel({super.key});

  @override
  State<ThemeEditorPanel> createState() => _ThemeEditorPanelState();
}

class _ThemeEditorPanelState extends State<ThemeEditorPanel> {
  late ThemeModel _working;
  late bool _isEditingExisting;

  // Name of the installed theme being edited, while it has one.
  String? _originalName;

  // Changes when the working theme is replaced, so the text fields start over.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    final existing = Themes.selected;
    _isEditingExisting = existing != null;
    _originalName = existing?.name;
    _working = existing?.clone() ?? _newTheme();
  }

  @override
  void dispose() {
    // Leaving the editor any other way than Save or Cancel (another mode, a
    // closed sidepanel) ends the preview too. Deferred because listeners of
    // `Themes` rebuild and the tree is locked while it unmounts.
    final working = _working;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (identical(Themes.preview, working)) Themes.setPreview(null);
    });
    super.dispose();
  }

  /// A theme with every colour at its default, named after today (Toxen3's
  /// `Custom Theme <date>`; the date is ISO because a `/` can't be in a
  /// folder name).
  static ThemeModel _newTheme() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, "0");
    return ThemeModel.withDefaults(
      name: "Custom Theme ${now.year}-${two(now.month)}-${two(now.day)}",
      displayName: "My Custom Theme",
      description: "A custom theme created in the theme editor",
    );
  }

  static Color _toColor(ThemeColorValue value) =>
      Color.fromARGB(255, value.r, value.g, value.b);

  static ThemeColorValue _fromColor(Color color) => (
    r: (color.r * 255).round().clamp(0, 255),
    g: (color.g * 255).round().clamp(0, 255),
    b: (color.b * 255).round().clamp(0, 255),
  );

  /// Applies [change] to the working theme and shows it.
  void _update(VoidCallback change, {bool restart = false}) {
    setState(() {
      change();
      if (restart) _generation++;
    });
    Themes.setPreview(_working);
  }

  void _newTheme_() {
    _isEditingExisting = false;
    _originalName = null;
    final theme = _newTheme();
    _update(() => _working = theme, restart: true);
  }

  void _resetToDefaults() {
    _update(() {
      _working.styles
        ..clear()
        ..addAll({
          for (final field in ThemeStyleTemplate.editable)
            field.key: field.defaultValue,
        });
      _working.backgroundImage = null;
      _working.sidepanelImage = null;
    }, restart: true);
  }

  /// Loads the colours of a preset and keeps name, description and images.
  void _loadPreset(ThemeColorValue accent) {
    _update(() {
      _working.styles
        ..clear()
        ..addAll({
          for (final field in ThemeStyleTemplate.editable)
            field.key: field.defaultValue,
        })
        ..["accentColor"] = accent;
    }, restart: true);
  }

  void _cancel() {
    Themes.setPreview(null);
    ToxenScope.of(context).shell.setMode(InteractionMode.player);
  }

  Future<void> _save() async {
    final services = ToxenScope.of(context);
    final working = _working;
    final isOtherTheme = !_isEditingExisting || working.name != _originalName;
    if (isOtherTheme && Themes.all.any((theme) => theme.name == working.name)) {
      final replace = await confirmToxen(
        context,
        title: "Replace theme",
        message:
            "A theme named \"${working.name}\" already exists. Saving "
            "replaces it.",
        confirmLabel: "Replace",
        danger: true,
      );
      if (!replace || !mounted) return;
    }
    try {
      await _copyImagesFromOriginal(services);
      await Themes.save(working);
    } on ToxenException catch (error) {
      Notify.error(error.message);
      return;
    }
    if (!mounted) return;
    Themes.setActive(working);
    Themes.setPreview(null);
    services.shell.setMode(InteractionMode.player);
    Notify.log("Saved the theme \"${working.label}\".");
  }

  /// A theme saved under a new name takes the images of the theme it was
  /// copied from along, because the stored file names are relative to the
  /// theme folder. A theme it replaces (confirmed in [_save]) loses its own
  /// image of the same name; a staged image is written by `Themes.save`.
  Future<void> _copyImagesFromOriginal(ToxenServices services) async {
    final original = _originalName;
    if (original == null || original == _working.name) return;
    final appData = services.platform.appData;
    for (final image in [_working.backgroundImage, _working.sidepanelImage]) {
      if (image == null || image.startsWith("data:")) continue;
      if (Themes.stagedImage(_working, image) != null) continue;
      final source = "${ThemeImageSource.themesFolder}/$original/$image";
      final target = "${ThemeImageSource.themesFolder}/${_working.name}/$image";
      if (!await appData.exists(source)) continue;
      await appData.copy(source, target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final colors = context.toxenColors;
    final theme = _working;
    return CustomScrollView(
      slivers: [
        SliverSectionHeader(
          title: "Theme Editor",
          animate: !Settings.get(SettingKeys.lowPerformanceMode),
          actions: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_isEditingExisting) ...[
                const ToxenBadge("New Theme"),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  ToxenButton(
                    icon: "arrow-left",
                    label: "Cancel",
                    variant: ToxenButtonVariant.outline,
                    compact: true,
                    onPressed: _cancel,
                  ),
                  ToxenButton(
                    label: "New Theme",
                    variant: ToxenButtonVariant.outline,
                    compact: true,
                    onPressed: _newTheme_,
                  ),
                  ToxenButton(
                    label: "Reset to Defaults",
                    variant: ToxenButtonVariant.outline,
                    compact: true,
                    onPressed: _resetToDefaults,
                  ),
                  ToxenButton(
                    icon: "device-floppy",
                    label: "Save & Apply",
                    compact: true,
                    onPressed: () => unawaited(_save()),
                  ),
                ],
              ),
            ],
          ),
        ),
        SliverPadding(
          padding: SidepanelSection.paddingOf(context),
          sliver: SliverToBoxAdapter(
            child: KeyedSubtree(
              key: ValueKey(_generation),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToxenAlert(
                    kind: _isEditingExisting
                        ? ToxenAlertKind.warning
                        : ToxenAlertKind.success,
                    title: _isEditingExisting
                        ? "Editing Existing Theme"
                        : "Creating New Theme",
                    message: _isEditingExisting
                        ? "You're editing an existing theme. Changes are "
                              "applied immediately for preview.\nUse "
                              "'Cancel' to discard changes or 'Save' to keep "
                              "them."
                        : "You're creating a new custom theme. Changes are "
                              "applied immediately for preview.\nUse "
                              "'Cancel' to discard and return to the "
                              "previous theme, or 'Save' to create the "
                              "theme.",
                  ),
                  const SizedBox(height: 24),
                  SectionGroup(
                    child: Expandable(
                      title: "Theme Information",
                      initiallyExpanded: true,
                      titleLeading: const ToxenIcon("code", size: 16),
                      child: _information(theme),
                    ),
                  ),
                  SectionGroup(
                    child: Expandable(
                      title: "Theme Images",
                      titleLeading: const ToxenIcon("photo", size: 16),
                      child: _images(services, theme),
                    ),
                  ),
                  for (final group in ThemeStyleTemplate.groups)
                    SectionGroup(
                      child: Expandable(
                        title: group,
                        initiallyExpanded: group == "Core Colors",
                        titleLeading: ToxenBadge(
                          "${ThemeStyleTemplate.inGroup(group).where((f) => !f.isDerived).length}",
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 16,
                          children: [
                            for (final field in ThemeStyleTemplate.inGroup(
                              group,
                            ))
                              if (!field.isDerived) _colorCard(field),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Divider(height: 1, color: colors.borderSecondary),
                  const SizedBox(height: 32),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      ToxenButton(
                        icon: "x",
                        label: "Cancel & Exit",
                        variant: ToxenButtonVariant.outline,
                        onPressed: _cancel,
                      ),
                      ToxenButton(
                        label: "Reset All",
                        variant: ToxenButtonVariant.outline,
                        onPressed: _resetToDefaults,
                      ),
                      ToxenButton(
                        icon: "device-floppy",
                        label: "Save Theme",
                        onPressed: () => unawaited(_save()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _information(ThemeModel theme) {
    final colors = context.toxenColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        ToxenTextInput(
          label: "Theme Name",
          hint: "Enter theme name",
          initialValue: theme.name,
          onChanged: (value) => setState(() {
            theme.name = value;
            theme.displayName = value;
          }),
        ),
        ToxenTextInput(
          label: "Display Name",
          hint: "Enter display name",
          initialValue: theme.displayName ?? theme.name,
          onChanged: (value) => setState(() => theme.displayName = value),
        ),
        ToxenTextInput(
          label: "Description",
          hint: "Describe your theme",
          initialValue: theme.description ?? "",
          minLines: 2,
          maxLines: 4,
          onChanged: (value) => setState(() => theme.description = value),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Load Preset Colors",
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final preset in ThemeModel.accentPresets.entries)
                  ToxenButton(
                    label: preset.key,
                    variant: ToxenButtonVariant.outline,
                    compact: true,
                    onPressed: () => _loadPreset(preset.value),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              "Load a preset color scheme while keeping your theme name and "
              "description",
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }

  Widget _images(ToxenServices services, ThemeModel theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        BackgroundFileSelector(
          source: ThemeImageSource(
            platform: services.platform,
            theme: theme,
            kind: ThemeImageKind.background,
          ),
          label: "Theme Background Image",
          description:
              "Default background for this theme. Shown when no song, "
              "playlist, or user default background is active.",
          value: theme.backgroundImage,
          onChanged: (file) => _update(() => theme.backgroundImage = file),
        ),
        BackgroundFileSelector(
          source: ThemeImageSource(
            platform: services.platform,
            theme: theme,
            kind: ThemeImageKind.sidepanel,
          ),
          label: "Theme Sidepanel Background",
          description:
              "Default sidepanel background for this theme. Overridden by "
              "the user's sidepanel background setting.",
          value: theme.sidepanelImage,
          onChanged: (file) => _update(() => theme.sidepanelImage = file),
        ),
      ],
    );
  }

  Widget _colorCard(ThemeStyleField field) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
        border: Border.all(color: colors.borderSecondary),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              field.title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (field.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                field.description,
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
            ],
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: ToxenBadge(field.cssVariable, color: colors.textMuted),
            ),
            const SizedBox(height: 12),
            ToxenColorInput(
              value: _toColor(_working.colorOf(field.key)),
              onChanged: (color) =>
                  _update(() => _working.styles[field.key] = _fromColor(color)),
            ),
          ],
        ),
      ),
    );
  }
}
