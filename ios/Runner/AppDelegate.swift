import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var isInCall: Bool = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance(),
      queue: .main
    ) { [weak self] notification in
      guard self?.isInCall == true,
            let info = notification.userInfo,
            let typeVal = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeVal),
            type == .ended else { return }
      try? AVAudioSession.sharedInstance().setActive(true)
    }

    let channel = FlutterMethodChannel(
      name: "com.quest.quest/call_hardware",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "setProximityEnabled":
        let enabled = (args?["enabled"] as? Bool) ?? false
        DispatchQueue.main.async {
          UIDevice.current.isProximityMonitoringEnabled = enabled
        }
        result(true)
      case "setKeepScreenOn":
        let enabled = (args?["enabled"] as? Bool) ?? false
        DispatchQueue.main.async {
          UIApplication.shared.isIdleTimerDisabled = enabled
        }
        result(true)
      case "setCallAudioMode":
        let inCall = (args?["inCall"] as? Bool) ?? false
        self.isInCall = inCall
        let session = AVAudioSession.sharedInstance()
        do {
          if inCall {
            try session.setCategory(
              .playAndRecord,
              mode: .voiceChat,
              options: [.allowBluetooth, .allowBluetoothA2DP]
            )
            try session.setActive(true)
          } else {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
          }
          result(true)
        } catch {
          result(false)
        }
      case "setSideKeyInterceptMode",
           "startCallForegroundService",
           "stopCallForegroundService":
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
