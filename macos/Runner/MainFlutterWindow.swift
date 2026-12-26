import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var notifications: DesktopNotifications?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // As large as on Linux and Windows, which MainMenu.xib says; its place there is no matter on a screen of any size.
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    let messenger = flutterViewController.engine.binaryMessenger
    FlutterMethodChannel(name: "porelo/window", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        guard call.method == "present" else { return result(FlutterMethodNotImplemented) }
        self?.present()
        result(true)
      }
    notifications = DesktopNotifications(messenger: messenger) { [weak self] in self?.present() }

    super.awakeFromNib()
  }

  /// Brings this window forward, for a second launch that asks the one already running, and for a clicked notification.
  private func present() {
    if isMiniaturized { deminiaturize(nil) }
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
  }
}
