import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/expandable.dart";
import "package:toxen/theme/kit/section_footer.dart";
import "package:toxen/theme/kit/section_group.dart";
import "package:toxen/theme/kit/section_header.dart";
import "package:toxen/theme/kit/toxen_action_sheet.dart";
import "package:toxen/theme/kit/toxen_alert.dart";
import "package:toxen/theme/kit/toxen_badge.dart";
import "package:toxen/theme/kit/toxen_button.dart";
import "package:toxen/theme/kit/toxen_checkbox.dart";
import "package:toxen/theme/kit/toxen_color_input.dart";
import "package:toxen/theme/kit/toxen_icon.dart";
import "package:toxen/theme/kit/toxen_icon_button.dart";
import "package:toxen/theme/kit/toxen_list_input.dart";
import "package:toxen/theme/kit/toxen_menu.dart";
import "package:toxen/theme/kit/toxen_modal.dart";
import "package:toxen/theme/kit/toxen_segmented.dart";
import "package:toxen/theme/kit/toxen_select.dart";
import "package:toxen/theme/kit/toxen_slider.dart";
import "package:toxen/theme/kit/toxen_tabs.dart";
import "package:toxen/theme/kit/toxen_text_input.dart";
import "package:toxen/theme/kit/toxen_tooltip.dart";
import "package:toxen/theme/toxen_colors.dart";

import "probes.dart";

/// One screenshot group of the gallery.
class GalleryGroup {
  /// Creates a group.
  const GalleryGroup({
    required this.id,
    required this.title,
    required this.builder,
    this.drive,
  });

  /// Name used by `--group`.
  final String id;

  /// Heading in the interactive index.
  final String title;

  /// Draws the group.
  final WidgetBuilder builder;

  /// Runs after the first frames, before the screenshot (opens a modal).
  final Future<void> Function(BuildContext context)? drive;
}

/// Every group, in index order.
final galleryGroups = <GalleryGroup>[
  GalleryGroup(id: "buttons", title: "Buttons", builder: _buttons),
  GalleryGroup(id: "inputs", title: "Text inputs", builder: _inputs),
  GalleryGroup(
    id: "toggles",
    title: "Checkbox, slider, tabs",
    builder: _toggles,
  ),
  GalleryGroup(id: "select", title: "Select (open)", builder: _select),
  GalleryGroup(id: "menu", title: "Menu (open)", builder: _menu),
  GalleryGroup(id: "color", title: "Colour input (open)", builder: _color),
  GalleryGroup(id: "sections", title: "Sections", builder: _sections),
  GalleryGroup(
    id: "feedback",
    title: "Alerts, badges, icons",
    builder: _feedback,
  ),
  GalleryGroup(
    id: "modal",
    title: "Modal",
    builder: _blank,
    drive: (context) async {
      unawaited(
        showToxenModal<void>(
          context,
          title: "Playlist Options - Late Night Drive",
          size: ToxenModalSize.lg,
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ToxenTextInput(
                label: "Name",
                initialValue: "Late Night Drive",
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ToxenButton(
                      label: "Rename",
                      icon: "edit",
                      variant: ToxenButtonVariant.light,
                      expand: true,
                      onPressed: () {},
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ToxenButton(
                      label: "Background",
                      icon: "photo",
                      variant: ToxenButtonVariant.light,
                      expand: true,
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const ToxenAlert(
                kind: ToxenAlertKind.error,
                title: "Danger zone",
                message: "Deleting a playlist doesn't delete its songs.",
              ),
            ],
          ),
          footerBuilder: (context) => Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ToxenButton(
                label: "Close",
                variant: ToxenButtonVariant.outline,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      );
    },
  ),
  GalleryGroup(
    id: "confirm",
    title: "Confirm",
    builder: _blank,
    drive: (context) async {
      unawaited(
        confirmToxen(
          context,
          title: "Delete playlist",
          message:
              "Delete \"Late Night Drive\"? Its songs stay in the library.",
          confirmLabel: "Delete",
          danger: true,
        ),
      );
    },
  ),
  GalleryGroup(
    id: "action-sheet",
    title: "Action sheet",
    builder: _blank,
    drive: (context) async {
      unawaited(
        showToxenActionSheet<String>(
          context,
          title: "Aurora - Night Drive",
          message: "Choose what to do with this song.",
          actions: const [
            ToxenActionSheetAction(
              label: "Edit info",
              value: "edit",
              icon: "edit",
            ),
            ToxenActionSheetAction(
              label: "Add to queue",
              value: "queue",
              icon: "list",
            ),
            ToxenActionSheetAction(
              label: "Copy settings",
              value: "copy",
              icon: "copy",
            ),
            ToxenActionSheetAction(label: "Locked", value: "x", enabled: false),
            ToxenActionSheetAction(
              label: "Delete...",
              value: "delete",
              icon: "trash",
              danger: true,
            ),
          ],
        ),
      );
    },
  ),
];

Widget _blank(BuildContext context) => const SizedBox.expand();

//#region Layout helpers

class _Page extends StatelessWidget {
  const _Page({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.toxenColors.primaryBg,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final child in children) Expanded(child: child)],
        ),
      ),
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Padding(
      padding: const EdgeInsets.only(right: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 12),
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 14), child: child),
        ],
      ),
    );
  }
}

Widget _hover(Widget child) => Probe(action: ProbeAction.hover, child: child);

//#endregion

//#region Groups

Widget _buttons(BuildContext context) {
  Widget row(ToxenButtonVariant variant, String label) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      ToxenButton(label: label, variant: variant, onPressed: () {}),
      _hover(ToxenButton(label: "Hover", variant: variant, onPressed: () {})),
      ToxenButton(label: "Disabled", variant: variant),
    ],
  );
  Widget tx(ToxenTxStyle style) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      ToxenButton(label: style.name, txStyle: style, onPressed: () {}),
      _hover(ToxenButton(label: "Hover", txStyle: style, onPressed: () {})),
    ],
  );
  return _Page(
    children: [
      _Column(
        title: "ToxenButton variants",
        children: [
          row(ToxenButtonVariant.standard, "Standard"),
          row(ToxenButtonVariant.filled, "Filled"),
          row(ToxenButtonVariant.outline, "Outline"),
          row(ToxenButtonVariant.light, "Light"),
          row(ToxenButtonVariant.danger, "Danger"),
        ],
      ),
      _Column(
        title: "Tx styles, icon, compact",
        children: [
          for (final style in ToxenTxStyle.values) tx(style),
          ToxenButton(
            label: "With icon",
            icon: "player-play",
            onPressed: () {},
          ),
          ToxenButton(label: "Compact", compact: true, onPressed: () {}),
          ToxenButton(label: "Expanded", expand: true, onPressed: () {}),
          const ToxenButton(
            label: "Show playing track and a very long label that overflows",
          ),
        ],
      ),
      _Column(
        title: "ToxenIconButton",
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ToxenIconButton(
                icon: "refresh",
                onPressed: () {},
                tooltip: "Reload",
              ),
              _hover(ToxenIconButton(icon: "search", onPressed: () {})),
              ToxenIconButton(
                icon: "arrows-shuffle",
                onPressed: () {},
                active: true,
              ),
              ToxenIconButton(icon: "trash", onPressed: () {}, danger: true),
              ToxenIconButton(icon: "x", onPressed: () {}, subtle: true),
              const ToxenIconButton(icon: "plus"),
              ToxenIconButton(
                icon: "menu-2",
                size: 44,
                iconSize: 22,
                onPressed: () {},
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

Widget _inputs(BuildContext context) {
  return _Page(
    children: [
      _Column(
        title: "ToxenTextInput",
        children: [
          const ToxenTextInput(
            label: "Title",
            hint: "Song title",
            description: "Shown in the song list and the app bar.",
          ),
          const ToxenTextInput(
            label: "Focused",
            initialValue: "Typing here",
            autofocus: true,
          ),
          _hover(const ToxenTextInput(label: "Hover", initialValue: "Hovered")),
          const ToxenTextInput(
            label: "Error",
            initialValue: "Duplicate",
            error: "A playlist with that name already exists.",
          ),
          const ToxenTextInput(
            label: "Disabled",
            initialValue: "Locked",
            enabled: false,
          ),
          ToxenTextInput(
            label: "File path (tap to browse)",
            initialValue: "/music/background.jpg",
            readOnly: true,
            leadingIcon: "photo",
            onTap: () {},
          ),
          const ToxenTextInput(
            label: "Password",
            initialValue: "secret",
            obscure: true,
          ),
          const ToxenTextInput(
            label: "Multiline",
            initialValue: "Line one\nLine two",
            minLines: 2,
            maxLines: 4,
          ),
        ],
      ),
      _Column(
        title: "ToxenListInput, ToxenSegmented",
        children: [
          ToxenListInput(
            label: "Tags",
            values: const ["synthwave", "night", "driving"],
            onChanged: (_) {},
          ),
          Probe(
            action: ProbeAction.hover,
            anchor: const Alignment(-0.97, -0.5),
            child: ToxenListInput(
              label: "Co-artists (chip hovered)",
              values: const ["Nova"],
              onChanged: (_) {},
            ),
          ),
          ToxenSegmented<String>(
            segments: const [
              ToxenSegment(value: "left", label: "Left", icon: "chevron-left"),
              ToxenSegment(
                value: "right",
                label: "Right",
                icon: "chevron-right",
              ),
              ToxenSegment(value: "bottom", label: "Vertical"),
            ],
            value: "left",
            onChanged: (_) {},
          ),
          ToxenSegmented<int>(
            segments: const [
              ToxenSegment(value: 0, label: "Title"),
              ToxenSegment(value: 1, label: "Artist"),
            ],
            value: 1,
            onChanged: null,
          ),
        ],
      ),
    ],
  );
}

class _ToggleState extends StatefulWidget {
  const _ToggleState();

  @override
  State<_ToggleState> createState() => _ToggleStateState();
}

class _ToggleStateState extends State<_ToggleState> {
  bool _a = true;
  bool _b = false;
  double _volume = 62;
  int _tab = 1;

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: [
        _Column(
          title: "ToxenCheckbox",
          children: [
            ToxenCheckbox(
              value: _a,
              onChanged: (v) => setState(() => _a = v),
              label: "Pause when the window loses focus",
              help: "Stops playback while another window is active.",
            ),
            ToxenCheckbox(
              value: _b,
              onChanged: (v) => setState(() => _b = v),
              label: "Unchecked",
            ),
            _hover(
              ToxenCheckbox(
                value: false,
                onChanged: (_) {},
                label: "Hovered",
                help: "Help line under a checkbox.",
              ),
            ),
            const ToxenCheckbox(
              value: true,
              onChanged: null,
              label: "Disabled checked",
            ),
          ],
        ),
        _Column(
          title: "ToxenSlider",
          children: [
            ToxenSlider(
              title: "Volume",
              value: _volume,
              min: 0,
              max: 100,
              label: ToxenSliderLabels.percent,
              onChanged: (v) => setState(() => _volume = v),
              description: "Master volume.",
            ),
            Probe(
              action: ProbeAction.drag,
              anchor: const Alignment(0.2, 0),
              child: ToxenSlider(
                title: "Intensity (dragging)",
                value: 1.5,
                min: 0.5,
                max: 2,
                divisions: 6,
                label: ToxenSliderLabels.multiplier,
                onChanged: (_) {},
              ),
            ),
            ToxenSlider(
              title: "Gain",
              value: -6,
              min: -24,
              max: 12,
              label: ToxenSliderLabels.decibel,
              onChanged: (_) {},
            ),
            ToxenSlider(
              title: "Crossfade",
              value: 4,
              min: 0,
              max: 12,
              label: ToxenSliderLabels.seconds,
              onChanged: null,
            ),
          ],
        ),
        _Column(
          title: "ToxenTabs",
          children: [
            ToxenTabs(
              tabs: const [
                ToxenTab(label: "General"),
                ToxenTab(label: "Visuals"),
                ToxenTab(label: "Controls"),
                ToxenTab(label: "Advanced"),
              ],
              selectedIndex: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            ToxenTabs(
              tabs: const [
                ToxenTab(label: "Theme", icon: "palette"),
                ToxenTab(label: "Background", icon: "photo"),
                ToxenTab(label: "Visualizer", icon: "wave-square"),
              ],
              selectedIndex: 0,
              onChanged: (_) {},
              bottomGap: 8,
            ),
          ],
        ),
      ],
    );
  }
}

Widget _toggles(BuildContext context) => const _ToggleState();

Widget _select(BuildContext context) {
  final options = [
    const ToxenSelectOption(value: "none", label: "<Default>"),
    const ToxenSelectOption(value: "bottom", label: "Bottom"),
    const ToxenSelectOption(value: "circle", label: "Singularity"),
    ToxenSelectOption(
      value: "heart",
      label: "Heart",
      rowBuilder: (context) => Row(
        children: [
          const ToxenIcon("player-play", size: 16),
          const SizedBox(width: 8),
          const Text("Heart (custom row)"),
        ],
      ),
    ),
    const ToxenSelectOption(
      value: "x",
      label: "Disabled option",
      enabled: false,
    ),
  ];
  return _Page(
    children: [
      _Column(
        title: "ToxenSelect closed",
        children: [
          ToxenSelect<String>(
            label: "Visualizer style",
            options: options,
            value: "bottom",
            onChanged: (_) {},
            description: "Used when a song sets none.",
          ),
          _hover(
            ToxenSelect<String>(
              label: "Hover",
              options: options,
              value: null,
              hint: "Choose one",
              onChanged: (_) {},
            ),
          ),
          ToxenSelect<String>(
            label: "Disabled",
            options: options,
            value: "none",
            onChanged: null,
          ),
        ],
      ),
      _Column(
        title: "ToxenSelect open",
        children: [
          Probe(
            action: ProbeAction.tap,
            child: ToxenSelect<String>(
              label: "Open, Singularity chosen",
              options: options,
              value: "circle",
              onChanged: (_) {},
            ),
          ),
        ],
      ),
    ],
  );
}

Widget _menu(BuildContext context) {
  return _Page(
    children: [
      _Column(
        title: "ToxenMenu open",
        children: [
          Probe(
            action: ProbeAction.tap,
            child: ToxenMenu(
              entries: [
                ToxenMenuItem(
                  label: "Settings",
                  icon: "settings",
                  shortcut: "Ctrl+,",
                  onPressed: () {},
                ),
                ToxenMenuItem(
                  label: "Reload library",
                  icon: "refresh",
                  shortcut: "Ctrl+R",
                  onPressed: () {},
                ),
                const ToxenMenuDivider(),
                const ToxenMenuItem(label: "Disabled", icon: "copy"),
                ToxenMenuItem(
                  label: "Chosen",
                  selected: true,
                  onPressed: () {},
                ),
                const ToxenMenuDivider(),
                ToxenMenuItem(
                  label: "Quit",
                  icon: "door-exit",
                  danger: true,
                  shortcut: "Ctrl+Q",
                  onPressed: () {},
                ),
              ],
              builder: (context, controller) => ToxenIconButton(
                icon: "caret-down",
                tooltip: "Menu",
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
            ),
          ),
        ],
      ),
      _Column(
        title: "ToxenTooltip",
        children: [
          Probe(
            action: ProbeAction.hover,
            child: ToxenTooltip(
              message: "Show playing track",
              waitDuration: Duration.zero,
              child: ToxenIconButton(icon: "search", onPressed: () {}),
            ),
          ),
        ],
      ),
    ],
  );
}

class _ColorDemo extends StatefulWidget {
  const _ColorDemo();

  @override
  State<_ColorDemo> createState() => _ColorDemoState();
}

class _ColorDemoState extends State<_ColorDemo> {
  Color _color = const Color(0xFF3B82F6);

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: [
        _Column(
          title: "ToxenColorInput open",
          children: [
            Probe(
              action: ProbeAction.tap,
              child: ToxenColorInput(
                label: "Accent colour",
                description: "Used for borders, buttons and the visualizer.",
                value: _color,
                onChanged: (c) => setState(() => _color = c),
              ),
            ),
          ],
        ),
        _Column(
          title: "closed, with alpha",
          children: [
            ToxenColorInput(
              label: "Shadow",
              value: const Color(0x80B6FFBA),
              withAlpha: true,
              onChanged: (_) {},
            ),
          ],
        ),
      ],
    );
  }
}

Widget _color(BuildContext context) => const _ColorDemo();

Widget _sections(BuildContext context) {
  final colors = context.toxenColors;
  return _Page(
    children: [
      _Column(
        title: "SectionHeader, SectionFooter",
        children: [
          SectionHeader(
            title: "Music",
            subtitle: "All Tracks",
            actions: Row(
              children: [
                ToxenButton(
                  label: "Change Playlist",
                  compact: true,
                  onPressed: () {},
                ),
                const SizedBox(width: 8),
                ToxenIconButton(icon: "refresh", onPressed: () {}),
                const SizedBox(width: 8),
                ToxenIconButton(icon: "search", onPressed: () {}),
              ],
            ),
            bottom: const ToxenTextInput(
              hint: "Search...",
              leadingIcon: "search",
            ),
          ),
          Container(
            height: 90,
            alignment: Alignment.center,
            color: colors.surfaceBg,
            child: Text(
              "scroll content",
              style: TextStyle(color: colors.textMuted),
            ),
          ),
          SectionFooter(
            child: Row(
              children: [
                ToxenButton(
                  label: "Save",
                  txStyle: ToxenTxStyle.action,
                  onPressed: () {},
                ),
                const SizedBox(width: 8),
                ToxenButton(
                  label: "Cancel",
                  variant: ToxenButtonVariant.outline,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ],
      ),
      _Column(
        title: "SectionGroup, Expandable",
        children: [
          SectionGroup(
            title: "Playback",
            icon: "player-play",
            child: ToxenCheckbox(
              value: true,
              onChanged: (_) {},
              label: "Crossfade",
              help: "Fades into the next song.",
            ),
          ),
          _hover(
            SectionGroup(
              title: "Hovered, collapsible",
              collapsible: true,
              child: const Text("Content"),
            ),
          ),
          const SectionGroup(
            title: "Collapsed",
            collapsible: true,
            initiallyExpanded: false,
            icon: "settings",
            last: true,
            child: Text("Hidden content"),
          ),
          const SizedBox(height: 16),
          const Expandable(
            title: "Core colours (open)",
            initiallyExpanded: true,
            child: Text("Expandable content"),
          ),
          const Expandable(title: "Text colours (closed)", child: SizedBox()),
        ],
      ),
    ],
  );
}

Widget _feedback(BuildContext context) {
  return _Page(
    children: [
      _Column(
        title: "ToxenAlert, ToxenBadge",
        children: [
          for (final kind in ToxenAlertKind.values)
            ToxenAlert(
              kind: kind,
              title: kind == ToxenAlertKind.info ? "Heads up" : null,
              message: "A ${kind.name} message, shown inline.",
            ),
          const Wrap(
            spacing: 8,
            children: [
              ToxenBadge("Desktop only"),
              ToxenBadge("New", solid: true),
              ToxenBadge("Error", color: Color(0xFFEF4444)),
            ],
          ),
        ],
      ),
      _Column(title: "Bundled icons", children: const [_IconGrid()]),
    ],
  );
}

class _IconGrid extends StatelessWidget {
  const _IconGrid();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: AssetManifest.loadFromAssetBundle(rootBundle).then(
        (manifest) => [
          for (final key in manifest.listAssets())
            if (key.startsWith("${ToxenIcon.assetFolder}/") &&
                key.endsWith(".svg"))
              key.substring(ToxenIcon.assetFolder.length + 1, key.length - 4),
        ]..sort(),
      ),
      builder: (context, snapshot) {
        final names = snapshot.data ?? const <String>[];
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final name in names)
              Tooltip(message: name, child: ToxenIcon(name, size: 20)),
          ],
        );
      },
    );
  }
}

//#endregion
