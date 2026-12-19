import Flutter
import UIKit
import UserNotifications

@MainActor
class SceneDelegate: FlutterSceneDelegate {
  private static let sharedLocationChannel = "com.alghaith.shared_location"
  static var pendingSharedLocationUri: String?

  override func scene(
    _ scene: UIScene,
    openURLContexts URLContexts: Set<UIOpenURLContext>
  ) {
    if let url = URLContexts.first?.url {
      Self.storeAndDeliver(url: url)
    }
    super.scene(scene, openURLContexts: URLContexts)
  }

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    // الإضافات سُجّلت مع تحميل الـ storyboard، وضغطة الإشعار لم تصل بعد.
    (UIApplication.shared.delegate as? AppDelegate)?.startFirebaseMessaging(
      openedBy: connectionOptions.notificationResponse?.notification.request.content.userInfo
    )
    if let url = connectionOptions.urlContexts.first?.url {
      Self.storeAndDeliver(url: url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  static func storeAndDeliver(url: URL) {
    let raw = url.absoluteString
    guard looksLikeLocation(raw) else { return }
    pendingSharedLocationUri = raw
    deliverIfPossible()
  }

  static func looksLikeLocation(_ raw: String) -> Bool {
    let lower = raw.lowercased()
    return lower.hasPrefix("geo:")
      || lower.contains("maps.google.")
      || lower.contains("google.com/maps")
      || lower.contains("maps.apple.com")
      || lower.contains("goo.gl/maps")
      || lower.contains("maps.app.goo.gl")
      || lower.hasPrefix("google.navigation:")
      || lower.hasPrefix("comgooglemaps:")
  }

  static func deliverIfPossible() {
    guard let uri = pendingSharedLocationUri else { return }
    guard let controller = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow })?
      .rootViewController as? FlutterViewController
    else { return }

    let channel = FlutterMethodChannel(
      name: sharedLocationChannel,
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.invokeMethod("onSharedLocation", arguments: uri)
  }
}
