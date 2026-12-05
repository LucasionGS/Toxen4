import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// `toxen://` links and files opened with Toxen (Finder, "Open With", `open`) arrive here, in
  /// the running app too, so a second launch never starts a second window.
  override func application(_ application: NSApplication, open urls: [URL]) {
    AppleLinks.shared.receive(urls)
    super.application(application, open: urls)
  }
}

/// Hands incoming URLs to Dart over `dev.ionnet.toxen/apple_links`. URLs that arrive before Dart
/// has called `ready` (a link that launched the app) are kept and sent then.
final class AppleLinks {
  static let shared = AppleLinks()

  private var channel: FlutterMethodChannel?
  private var isReady = false
  private var pending: [URL] = []

  /// Called from `MainFlutterWindow` once the Flutter view controller exists.
  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "dev.ionnet.toxen/apple_links", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "ready" {
        self?.isReady = true
        self?.flush()
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  func receive(_ urls: [URL]) {
    pending.append(contentsOf: urls)
    if isReady { flush() }
  }

  private func flush() {
    guard let channel = channel, !pending.isEmpty else { return }
    let urls = pending
    pending = []
    channel.invokeMethod(
      "open",
      arguments: [
        "links": urls.filter { !$0.isFileURL }.map { $0.absoluteString },
        "files": urls.filter { $0.isFileURL }.map { $0.path },
      ])
  }
}
