import "dart:io";

/// Ends the app's process at once on Linux, Windows and macOS, and returns
/// elsewhere.
///
/// A desktop app that lets Flutter close normally tears the engine down
/// first, and native libraries (the tray library, the GPU driver) then crash
/// in their own exit-time cleanup. The crash leaves a core dump that holds
/// the close up by a second or more. Exiting while the engine is still up
/// skips that teardown, so call this only once everything is saved.
void endDesktopProcess() {
  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) exit(0);
}
