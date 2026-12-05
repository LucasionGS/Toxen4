import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    AppleLinks.shared.attach(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

/// Hands incoming URLs to Dart over `dev.ionnet.toxen/apple_links` and opens the share sheet. URLs
/// that arrive before Dart has called `ready` (a link or file that launched the app) are kept and
/// sent then.
final class AppleLinks {
  static let shared = AppleLinks()

  private var channel: FlutterMethodChannel?
  private var isReady = false
  private var pending: [URL] = []

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "dev.ionnet.toxen/apple_links", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "ready":
        self?.isReady = true
        self?.flush()
        result(nil)
      case "share":
        let paths = (call.arguments as? [String: Any])?["paths"] as? [String] ?? []
        self?.share(paths: paths, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  /// Called by `SceneDelegate` for every URL the system opens with Toxen.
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
        "files": urls.filter { $0.isFileURL }.compactMap { copyToTemporary($0) },
      ])
  }

  /// Files opened in place belong to another app. Copies one into the temporary folder while the
  /// security scope is open, so Dart reads a plain path. Returns nil when it can't be copied.
  private func copyToTemporary(_ url: URL) -> String? {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("toxen-opened", isDirectory: true)
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let target = folder.appendingPathComponent(url.lastPathComponent)
      try FileManager.default.copyItem(at: url, to: target)
      return target.path
    } catch {
      NSLog("Toxen: couldn't copy \(url.lastPathComponent): \(error)")
      return nil
    }
  }

  private func share(paths: [String], result: @escaping FlutterResult) {
    let items = paths.map { URL(fileURLWithPath: $0) }
    guard !items.isEmpty else {
      result(FlutterError(code: "no_files", message: "Nothing to share.", details: nil))
      return
    }
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    guard var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
      result(FlutterError(code: "no_window", message: "No window to show it in.", details: nil))
      return
    }
    while let presented = top.presentedViewController { top = presented }
    let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
    // iPad shows the sheet as a popover and needs somewhere to point at
    sheet.popoverPresentationController?.sourceView = top.view
    sheet.popoverPresentationController?.sourceRect = CGRect(
      x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
    sheet.popoverPresentationController?.permittedArrowDirections = []
    top.present(sheet, animated: true) { result(nil) }
  }
}
