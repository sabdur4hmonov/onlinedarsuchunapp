import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let screenCapture = ScreenCaptureStream()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    let screen = FlutterMethodChannel(name: "uz.onlinedars.student/screen", binaryMessenger: messenger)
    screen.setMethodCallHandler { call, result in
      if call.method == "isCaptured" {
        result(UIScreen.main.isCaptured)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    let changes = FlutterEventChannel(name: "uz.onlinedars.student/screen/events", binaryMessenger: messenger)
    changes.setStreamHandler(screenCapture)
  }
}

private final class ScreenCaptureStream: NSObject, FlutterStreamHandler {
  private var observer: NSObjectProtocol?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    stop()
    observer = NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification,
      object: nil,
      queue: .main
    ) { _ in
      events(UIScreen.main.isCaptured)
    }
    events(UIScreen.main.isCaptured)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stop()
    return nil
  }

  private func stop() {
    if let observer = observer {
      NotificationCenter.default.removeObserver(observer)
      self.observer = nil
    }
  }

  deinit {
    stop()
  }
}
