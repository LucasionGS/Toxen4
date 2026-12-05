import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// A link or file that launched the app.
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    AppleLinks.shared.receive(connectionOptions.urlContexts.map { $0.url })
  }

  /// A link or file opened while the app runs (Files, "Open in Toxen", a `toxen://` link).
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    AppleLinks.shared.receive(URLContexts.map { $0.url })
  }
}
