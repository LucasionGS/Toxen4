import "dart:async";

import "package:flutter/gestures.dart";
import "package:material_ui/material_ui.dart";

/// How a [Probe] drives its child after the first frames.
enum ProbeAction {
  /// A mouse pointer rests over the child's centre (hover look).
  hover,

  /// A mouse click on the child's centre (opens selects, menus, pickers).
  tap,

  /// A mouse button held down on the child at [Probe.anchor].
  press,

  /// A press followed by a short drag to the right (slider label bubble).
  drag,
}

int _nextDevice = 100;

/// Wraps a gallery widget and replays a pointer on it with synthetic events,
/// so a screenshot shows hover and open states without a real mouse.
class Probe extends StatefulWidget {
  /// Creates a probe running [action] on [child] after [delay].
  const Probe({
    super.key,
    required this.action,
    required this.child,
    this.delay = const Duration(milliseconds: 350),
    this.anchor = const Alignment(0, 0),
  });

  /// What the synthetic pointer does.
  final ProbeAction action;

  /// The widget being probed.
  final Widget child;

  /// Wait after the first frame.
  final Duration delay;

  /// Point of the child the pointer goes to, as an alignment.
  final Alignment anchor;

  @override
  State<Probe> createState() => _ProbeState();
}

class _ProbeState extends State<Probe> {
  final _key = GlobalKey();
  final _device = _nextDevice++;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _run);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _run() {
    if (!mounted) return;
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    final local = widget.anchor.alongSize(box.size);
    final position = box.localToGlobal(local) * ratio;
    final binding = GestureBinding.instance;
    void send(PointerEvent event) => binding.handlePointerEvent(event);
    const kind = PointerDeviceKind.mouse;
    final id = view.viewId;
    send(
      PointerAddedEvent(
        viewId: id,
        device: _device,
        kind: kind,
        position: position,
      ),
    );
    send(
      PointerHoverEvent(
        viewId: id,
        device: _device,
        kind: kind,
        position: position,
      ),
    );
    switch (widget.action) {
      case ProbeAction.hover:
        break;
      case ProbeAction.tap:
        send(
          PointerDownEvent(
            viewId: id,
            device: _device,
            kind: kind,
            position: position,
            buttons: kPrimaryButton,
          ),
        );
        send(
          PointerUpEvent(
            viewId: id,
            device: _device,
            kind: kind,
            position: position,
          ),
        );
      case ProbeAction.press:
        send(
          PointerDownEvent(
            viewId: id,
            device: _device,
            kind: kind,
            position: position,
            buttons: kPrimaryButton,
          ),
        );
      case ProbeAction.drag:
        send(
          PointerDownEvent(
            viewId: id,
            device: _device,
            kind: kind,
            position: position,
            buttons: kPrimaryButton,
          ),
        );
        for (var step = 1; step <= 3; step++) {
          send(
            PointerMoveEvent(
              viewId: id,
              device: _device,
              kind: kind,
              position: position + Offset(step * 4.0, 0),
              delta: const Offset(4, 0),
              buttons: kPrimaryButton,
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(key: _key, child: widget.child);
  }
}
