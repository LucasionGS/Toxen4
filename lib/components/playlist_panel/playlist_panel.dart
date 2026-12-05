import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "create_playlist_form.dart";
import "phone_playlist_panel.dart";
import "playlist_card.dart";
import "playlist_options_dialog.dart";

/// The Playlist section: playlist cards, create form and options (Toxen3
/// `PlaylistPanel.tsx`; PL-02, PL-03, PL-04, PL-06).
///
/// On the mobile layout it is the [PhonePlaylistPanel] instead.
///
/// The first card is "No playlist"; choosing a card makes it the active
/// playlist, and a right click or long press opens its options. Reads
/// services with `ToxenScope.of(context)`.
class PlaylistPanel extends StatefulWidget {
  /// Creates the widget.
  const PlaylistPanel({super.key});

  @override
  State<PlaylistPanel> createState() => _PlaylistPanelState();
}

class _PlaylistPanelState extends State<PlaylistPanel> {
  // `.playlist-list`: gap 0.75rem
  static const _cardGap = 13.5;
  static const _sectionGap = 16.0;

  bool _isFormOpen = false;

  @override
  Widget build(BuildContext context) {
    // The phone gets tiles and pages instead of the desktop's cards
    if (ToxenLayoutScope.isMobileOf(context)) return const PhonePlaylistPanel();
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Playlists.listenable,
      builder: (context, _) {
        final playlists = Playlists.all;
        final active = Playlists.active;
        return CustomScrollView(
          slivers: [
            SliverSectionHeader(
              title: "Playlist Manager",
              // Toxen3 puts the badge at the right of the title; the kit
              // header only has a line under it
              actions: Align(
                alignment: Alignment.centerRight,
                child: ToxenBadge(
                  "${playlists.length}",
                  color: colors.infoColor,
                ),
              ),
            ),
            SliverPadding(
              padding: SidepanelSection.paddingOf(context),
              sliver: SliverList.list(
                children: [
                  if (_isFormOpen)
                    CreatePlaylistForm(
                      onClose: () => setState(() => _isFormOpen = false),
                    )
                  else
                    _buildButtons(context),
                  const SizedBox(height: _sectionGap),
                  PlaylistCard(
                    playlist: null,
                    isCurrent: active == null,
                    onTap: () => Playlists.setActive(null),
                  ),
                  for (final playlist in playlists) ...[
                    const SizedBox(height: _cardGap),
                    PlaylistCard(
                      key: ValueKey(playlist.id),
                      playlist: playlist,
                      isCurrent: identical(active, playlist),
                      onTap: () => Playlists.setActive(playlist),
                      onOptions: () => _showOptions(playlist),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ToxenButton(
            label: "Music Panel",
            icon: "music",
            variant: ToxenButtonVariant.light,
            expand: true,
            onPressed: () =>
                ToxenScope.of(context).shell.openSection("songPanel"),
          ),
        ),
        const SizedBox(width: _sectionGap),
        Expanded(
          child: ToxenButton(
            label: "Add Playlist",
            icon: "plus",
            variant: ToxenButtonVariant.filled,
            expand: true,
            onPressed: () => setState(() => _isFormOpen = true),
          ),
        ),
      ],
    );
  }

  void _showOptions(Playlist playlist) =>
      showPlaylistOptions(context, playlist);
}
