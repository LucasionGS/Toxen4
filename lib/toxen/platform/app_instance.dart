/// The running app as the OS sees it (`DSK-04`, `DL-02`): the arguments it
/// was launched with, and the arguments of later launches that the OS or the
/// runner handed to it instead of starting a second copy.
///
/// Each argument is a `toxen://` link or an absolute file path. On Linux the
/// runner is a unique `GApplication`, on Windows a named mutex plus
/// `WM_COPYDATA`, and on Android `toxen://` intents arrive at the one
/// activity. The runner focuses the window before it forwards anything.
///
/// `ChannelAppInstance` on the native platforms, [NoAppInstance] on the web
/// and in the tools. Exposed as `ToxenPlatform.instance`; `DeepLinkHandler`
/// is the only reader.
abstract interface class AppInstance {
  /// The arguments this process was started with. Reading them also tells
  /// the runner that the app is ready for [forwardedArguments], so call it
  /// once, after listening. Empty when there were none or the runner doesn't
  /// pass them on.
  Future<List<String>> launchArguments();

  /// The arguments of each later launch, one event per launch.
  Stream<List<String>> get forwardedArguments;
}

/// [AppInstance] for the web and the tools: no arguments, ever.
final class NoAppInstance implements AppInstance {
  /// Creates the no-op instance.
  const NoAppInstance();

  @override
  Future<List<String>> launchArguments() async => const [];

  @override
  Stream<List<String>> get forwardedArguments => const Stream.empty();
}
