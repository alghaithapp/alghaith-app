import Flutter
import UIKit
import UserNotifications
import GoogleMaps
import FirebaseMessaging
import AVFoundation

@main
@MainActor
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  var audioRecorder: AVAudioRecorder?
  var audioOutputPath: String?
  // إضافة Firebase Messaging بانتظار تفعيلها — انظر startFirebaseMessaging.
  private var pendingMessagingPlugin: NSObject?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GMSServices.provideAPIKey("AIzaSyBX720zCrccLT6ZKrc_o7r9tr0TAHDsy8c")
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    application.registerForRemoteNotifications()
    // الإشعارات تضع الرقم 1 على الأيقونة — يُمسح كلما فُتح التطبيق، وعند مغادرته أيضاً
    // لأن الإشعار الواصل وهو مفتوح يضع الرقم وقد رآه المستخدم.
    for name in [
      UIApplication.didBecomeActiveNotification,
      UIApplication.didEnterBackgroundNotification,
    ] {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
        Task { @MainActor in AppDelegate.clearAppBadge() }
      }
    }
    // إن سُجّلت الإضافات قبل هذا الإشعار فإن Firebase Messaging يلتقطه بنفسه.
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(launchNotificationPosted),
      name: UIApplication.didFinishLaunchingNotification,
      object: nil
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  @objc private func launchNotificationPosted() {
    pendingMessagingPlugin = nil
  }

  // firebase_messaging 15.x لا يركّب مستقبِلاته إلا داخل معالج انتهاء الإطلاق، ومع UIScene
  // تُسجَّل الإضافات بعده، فلا يظهر إشعار والتطبيق مفتوح. نستدعي المعالج نفسه مرة واحدة.
  // يُحذف عند الترقية إلى 16 التي تدعم UIScene.
  func startFirebaseMessaging(openedBy userInfo: [AnyHashable: Any]?) {
    let selector = NSSelectorFromString("application_onDidFinishLaunchingNotification:")
    guard let plugin = pendingMessagingPlugin, plugin.responds(to: selector) else { return }
    pendingMessagingPlugin = nil
    // getInitialMessage لا يعيد الإشعار إلا إذا طابق معرّفه _notificationOpenedAppID، وهذا لا
    // يُضبط إلا في didReceive الذي قد لا يصل الإضافة أو يتأخر عن سؤال Dart. نضبطه من المشهد.
    if let messageID = userInfo?["gcm.message_id"] as? String,
      class_getInstanceVariable(type(of: plugin), "_notificationOpenedAppID") != nil
    {
      plugin.setValue(messageID, forKey: "_notificationOpenedAppID")
    }
    let launchInfo: [AnyHashable: Any]? = userInfo.map {
      [UIApplication.LaunchOptionsKey.remoteNotification.rawValue: $0]
    }
    plugin.perform(
      selector,
      with: NSNotification(
        name: UIApplication.didFinishLaunchingNotification,
        object: UIApplication.shared,
        userInfo: launchInfo
      )
    )
  }

  static func clearAppBadge() {
    if #available(iOS 16.0, *) {
      UNUserNotificationCenter.current().setBadgeCount(0) { _ in }
    } else {
      UIApplication.shared.applicationIconBadgeNumber = 0
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // يفعّلها SceneDelegate ومعه الإشعار الذي فتح التطبيق؛ والـ Task احتياط إن لم يصل إليه.
    pendingMessagingPlugin =
      engineBridge.pluginRegistry.valuePublished(byPlugin: "FLTFirebaseMessagingPlugin")
    Task { @MainActor in self.startFirebaseMessaging(openedBy: nil) }

    // في Flutter 3.38+ لم يعد FlutterImplicitEngineBridge يعرض binaryMessenger مباشرة؛
    // نحصل عليه من registrar plugin (API مستقر).
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "com.alghaith.audio_recorder") else {
      return
    }
    let messenger = registrar.messenger()

    let audioChannel = FlutterMethodChannel(
      name: "com.alghaith.audio_recorder",
      binaryMessenger: messenger
    )
    audioChannel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      guard let self = self else {
        result(FlutterError(code: "NO_SELF", message: "AppDelegate unavailable", details: nil))
        return
      }
      switch call.method {
      case "start":
        self.startRecording(result: result)
      case "stop":
        self.stopRecording(result: result)
      case "cancel":
        self.cancelRecording(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let sharedLocationChannel = FlutterMethodChannel(
      name: "com.alghaith.shared_location",
      binaryMessenger: messenger
    )
    sharedLocationChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      switch call.method {
      case "consumePendingSharedLocation":
        let pending = SceneDelegate.pendingSharedLocationUri
        SceneDelegate.pendingSharedLocationUri = nil
        result(pending)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // سلّم أي موقع معلّق بعد جاهزية المحرك.
    SceneDelegate.deliverIfPossible()
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    SceneDelegate.storeAndDeliver(url: url)
    return super.application(app, open: url, options: options)
  }

  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Messaging.messaging().apnsToken = deviceToken
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  private func startRecording(result: @escaping FlutterResult) {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playAndRecord, mode: .default)
      try session.setActive(true)
      session.requestRecordPermission { granted in
        guard granted else {
          result(FlutterError(code: "PERMISSION_DENIED", message: "Microphone permission denied", details: nil))
          return
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("audio")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("voice_\(Int(Date().timeIntervalSince1970 * 1000)).m4a")
        let settings: [String: Any] = [
          AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
          AVSampleRateKey: 44100,
          AVNumberOfChannelsKey: 1,
          AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        do {
          let recorder = try AVAudioRecorder(url: path, settings: settings)
          recorder.record()
          self.audioRecorder = recorder
          self.audioOutputPath = path.path
          result(path.path)
        } catch {
          result(FlutterError(code: "RECORD_START_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    } catch {
      result(FlutterError(code: "AUDIO_SESSION_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  private func stopRecording(result: @escaping FlutterResult) {
    audioRecorder?.stop()
    audioRecorder = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    result(audioOutputPath)
  }

  private func cancelRecording(result: @escaping FlutterResult) {
    audioRecorder?.stop()
    audioRecorder = nil
    if let p = audioOutputPath {
      try? FileManager.default.removeItem(atPath: p)
    }
    audioOutputPath = nil
    result(true)
  }
}
