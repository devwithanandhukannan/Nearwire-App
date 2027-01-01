import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var chime: AVAudioPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // The one thing the app asks of iOS directly: play its short chime.
    let messenger = engineBridge.applicationRegistrar.messenger()
    FlutterMethodChannel(name: "nearwire/device", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        guard call.method == "sound", let path = call.arguments as? String else {
          return result(FlutterMethodNotImplemented)
        }
        // Ambient: respects the silent switch and other audio.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        self?.chime = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
        self?.chime?.play()
        result(nil)
      }
  }
}
