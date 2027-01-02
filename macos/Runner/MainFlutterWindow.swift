import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // The window must survive being closed, to be shown again.
    self.isReleasedWhenClosed = false
    self.contentMinSize = NSSize(width: 420, height: 640)

    RegisterGeneratedPlugins(registry: flutterViewController)

    FlutterMethodChannel(
      name: "nearwire/window", binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setMethodCallHandler { [weak self] call, result in
      guard call.method == "forward" else { return result(FlutterMethodNotImplemented) }
      self?.comeForward()
      result(nil)
    }

    super.awakeFromNib()
  }

  /// Shows the window over the others, without taking the keyboard: whatever
  /// is being typed elsewhere must not answer the question.
  private func comeForward() {
    if NSApp.isHidden { NSApp.unhideWithoutActivation() }
    if isMiniaturized { deminiaturize(nil) }
    orderFrontRegardless()
    if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
  }
}
