import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 다시 만날 시각 기기 알림이 앱을 보는 중에도 배너로 뜨게(flutter_local_notifications)
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let r = engineBridge.pluginRegistry.registrar(forPlugin: "TripinHaptics") { TripinHaptics.register(with: r) }
  }
}

// 명세 §8.4: 햅틱 채널. 새 파일을 만들면 project.pbxproj 편집이 필요해 같은 파일 아래에 둔다.
final class TripinHaptics: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "tripin/haptics", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(TripinHaptics(), channel: channel)
  }
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arg = call.arguments as? String
    switch call.method {
    case "selection": UISelectionFeedbackGenerator().selectionChanged()
    case "impact":
      let style: UIImpactFeedbackGenerator.FeedbackStyle =
        arg == "rigid" ? .rigid : arg == "heavy" ? .heavy : arg == "medium" ? .medium : .light
      UIImpactFeedbackGenerator(style: style).impactOccurred()
    case "notify":
      let type: UINotificationFeedbackGenerator.FeedbackType =
        arg == "success" ? .success : arg == "warning" ? .warning : .error
      UINotificationFeedbackGenerator().notificationOccurred(type)
    default: result(FlutterMethodNotImplemented); return
    }
    result(nil)
  }
}
