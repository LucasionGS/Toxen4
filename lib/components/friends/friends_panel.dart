import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/account.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "friend_row.dart";
import "friends_controller.dart";

/// The Friends section (Toxen3 `FriendsPanel`; `FRN-01` to `FRN-05`): add a
/// friend by e-mail, answer requests, and see who is online and what they
/// play. Shown only while signed in (`SidepanelSection.visibleWhen`).
///
/// Reads the friends routes and the shared socket from
/// `ToxenScope.of(context).server`.
class FriendsPanel extends StatefulWidget {
  /// Creates the panel. [controller] replaces the one it would make from the
  /// scope (tests and the parity screens); the caller disposes it then.
  const FriendsPanel({super.key, this.controller});

  /// The state to show, `null` = made from the scope and loaded.
  final FriendsController? controller;

  @override
  State<FriendsPanel> createState() => _FriendsPanelState();
}

class _FriendsPanelState extends State<FriendsPanel> {
  final _email = TextEditingController();
  FriendsController? _own;

  FriendsController get _controller => widget.controller ?? _own!;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.controller != null || _own != null) return;
    final server = ToxenScope.of(context).server;
    _own = FriendsController(
      api: server.friends,
      socket: server.socket,
      myId: Account.user?.id ?? -1,
    );
    unawaited(_own!.refresh());
  }

  @override
  void dispose() {
    _email.dispose();
    _own?.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (await _controller.add(_email.text)) _email.clear();
  }

  @override
  Widget build(BuildContext context) {
    final padding = SidepanelSection.paddingOf(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: padding,
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _content(context, _controller),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _content(BuildContext context, FriendsController controller) {
    final colors = context.toxenColors;
    final friends = controller.friends;
    final pending = controller.pending;
    final divider = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Divider(height: 1, color: colors.borderSecondary),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading("Add Friend", isFirst: true),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: ToxenTextInput(
                controller: _email,
                hint: "friend@example.com",
                enabled: !controller.isAdding,
                keyboardType: TextInputType.emailAddress,
                onSubmitted: (_) => unawaited(_add()),
              ),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              icon: "user-plus",
              label: controller.isAdding ? "Adding…" : "Add",
              onPressed: _email.text.trim().isEmpty || controller.isAdding
                  ? null
                  : () => unawaited(_add()),
            ),
          ],
        ),
        if (pending.isNotEmpty) ...[
          divider,
          _Heading("Pending Requests — ${pending.length}"),
          for (final request in pending)
            FriendRow(
              key: ValueKey("pending-${request.id}"),
              name: request.requester.name,
              subtitle: request.requester.email,
              actions: [
                FriendAction(
                  icon: "check",
                  tooltip: "Accept",
                  onPressed: () => unawaited(controller.accept(request)),
                ),
                FriendAction(
                  icon: "x",
                  tooltip: "Decline",
                  danger: true,
                  onPressed: () => unawaited(controller.decline(request)),
                ),
              ],
            ),
        ],
        divider,
        _Heading(
          controller.isLoading ? "Friends" : "Friends — ${friends.length}",
        ),
        if (!controller.isLoading && friends.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            child: Text(
              "No friends yet. Add someone!",
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 15),
            ),
          ),
        for (final friendship in friends)
          FriendRow(
            key: ValueKey("friend-${friendship.id}"),
            name: controller.friendOf(friendship).name,
            showStatus: true,
            presence: controller.presenceOf(controller.friendOf(friendship)),
            actions: [
              FriendAction(
                icon: "user-minus",
                tooltip: "Remove friend",
                danger: true,
                onPressed: () => unawaited(controller.remove(friendship)),
              ),
            ],
          ),
        divider,
        Text(
          "Friends see what you're listening to in real time",
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.textSecondary, fontSize: 13),
        ),
      ],
    );
  }
}

/// An uppercase heading of the panel (`h2`).
class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.isFirst = false});

  final String text;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 0 : 6, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: context.toxenColors.textSecondary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 16 * 0.06,
        ),
      ),
    );
  }
}
