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

    let shareChannel = FlutterMethodChannel(
      name: "com.quest.quest/share_methods",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    shareChannel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "shareOutbound":
        let text = args?["text"] as? String
        let title = args?["title"] as? String
        let filePaths = (args?["filePaths"] as? [String]) ?? []
        DispatchQueue.main.async {
          var items: [Any] = []
          for path in filePaths {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
              items.append(url)
            }
          }
          if let text = text, !text.isEmpty {
            items.append(text)
          }
          guard !items.isEmpty,
                let rootVC = UIApplication.shared.connectedScenes
                  .compactMap({ $0 as? UIWindowScene })
                  .flatMap({ $0.windows })
                  .first(where: { $0.isKeyWindow })?.rootViewController else {
            result(false)
            return
          }
          var topVC = rootVC
          while let presented = topVC.presentedViewController {
            topVC = presented
          }
          let activityVC = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
          )
          if let title = title, !title.isEmpty {
            activityVC.setValue(title, forKey: "subject")
          }
          if let popover = activityVC.popoverPresentationController {
            popover.sourceView = topVC.view
            popover.sourceRect = CGRect(
              x: topVC.view.bounds.midX,
              y: topVC.view.bounds.midY,
              width: 0,
              height: 0
            )
            popover.permittedArrowDirections = []
          }
          topVC.present(activityVC, animated: true)
          result(true)
        }
      case "getInitialShare":
        result(nil)
      case "clearInboundCache",
           "pushDirectShareContact",
           "clearDirectShareContacts":
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
