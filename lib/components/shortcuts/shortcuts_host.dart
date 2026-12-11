import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";

import "../../toxen/interaction_mode.dart";
import "../shell/toxen_scope.dart";
import "shortcut_activators.dart";
import "toxen_shortcuts.dart";

/// Puts [toxenShortcuts] over [child] as Flutter `Shortcuts` and `Actions`
/// (`NAV-12`, `KEY-*`).
///
/// Ctrl is Cmd on macOS. Shortcuts marked `ignoresTextInput` (Space, Esc)
/// don't fire while a text field has focus, so typing a space works, and
/// ones whose `isAvailable` says no on this platform do nothing. A control
/// that handles the key itself (a focused button taking Space, a modal
/// taking Esc) wins because it sits deeper in the focus tree.
///
/// Mount it once above the shell, inside `ToxenScope`. The host keeps
/// keyboard focus inside itself while nothing else has it, so the keys keep
/// working after a click on the background or after a field lost focus.
class ShortcutsHost extends StatefulWidget {
  /// Creates the host. [shortcuts] defaults to [toxenShortcuts]; [isMac]
  /// defaults to the running platform, and tests override both.
  const ShortcutsHost({
    super.key,
    required this.child,
    this.shortcuts,
    this.isMac,
  });

  /// The app below.
  final Widget child;

  /// The shortcuts to bind; null = [toxenShortcuts].
  final List<ToxenShortcut>? shortcuts;

  /// Whether Ctrl maps to Cmd; null = the running platform is macOS.
  final bool? isMac;

  @override
  State<ShortcutsHost> createState() => _ShortcutsHostState();
}

class _ShortcutsHostState extends State<ShortcutsHost> {
  final _focusNode = FocusNode(debugLabel: "ShortcutsHost");
  Map<ShortcutActivator, Intent> _bindings = const {};

  bool get _isMac =>
      widget.isMac ?? defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    _bindings = _buildBindings();
    FocusManager.instance.addListener(_reclaimFocus);
  }

  @override
  void didUpdateWidget(ShortcutsHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shortcuts != oldWidget.shortcuts ||
        widget.isMac != oldWidget.isMac) {
      _bindings = _buildBindings();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaimFocus);
    _focusNode.dispose();
    super.dispose();
  }

  Map<ShortcutActivator, Intent> _buildBindings() => {
    for (final shortcut in widget.shortcuts ?? toxenShortcuts)
      for (final activator in shortcut.activators)
        platformActivator(activator, isMac: _isMac): _ShortcutIntent(shortcut),
  };

  /// Takes focus back when it fell above the host, so the shortcuts still
  /// reach this subtree. Key events start at the focused node and only go up,
  /// so focus on the view's scope (left there when a focused section or
  /// field is removed) would skip the shortcuts entirely.
  void _reclaimFocus() {
    if (!mounted || _focusNode.hasFocus) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary != null && !_focusNode.ancestors.contains(primary)) return;
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    return Shortcuts(
      shortcuts: _bindings,
      child: Actions(
        actions: {_ShortcutIntent: _ShortcutAction(services)},
        child: Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (node, event) => _onLiveKey(services, event),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Gives Live mode the key first (it sits below the `Shortcuts`), so a pad's
/// key fires the pad instead of a shortcut. Typing in a text field and the
/// editors never fire pads.
KeyEventResult _onLiveKey(ToxenServices services, KeyEvent event) {
  final canFire =
      services.shell.mode == InteractionMode.player &&
      !_isTextFieldFocused(null);
  return services.livePads.handleKeyEvent(event, canFire: canFire)
      ? KeyEventResult.handled
      : KeyEventResult.ignored;
}

/// Carries the registry entry a key combination stands for.
class _ShortcutIntent extends Intent {
  const _ShortcutIntent(this.shortcut);

  final ToxenShortcut shortcut;
}

class _ShortcutAction extends ContextAction<_ShortcutIntent> {
  _ShortcutAction(this.services);

  final ToxenServices services;

  @override
  bool isEnabled(_ShortcutIntent intent, [BuildContext? context]) {
    final shortcut = intent.shortcut;
    if (!shortcut.isAvailable(services)) return false;
    return !(shortcut.ignoresTextInput && _isTextFieldFocused(context));
  }

  @override
  Object? invoke(_ShortcutIntent intent, [BuildContext? context]) {
    intent.shortcut.run(services);
    return null;
  }
}

/// Whether the focused widget is inside an editable text.
bool _isTextFieldFocused(BuildContext? focusContext) {
  final context = focusContext ?? FocusManager.instance.primaryFocus?.context;
  return context?.findAncestorStateOfType<EditableTextState>() != null;
}
