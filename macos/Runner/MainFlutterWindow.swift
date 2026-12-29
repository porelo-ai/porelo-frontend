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
        switch call.method {
        case "present":
          self?.present()
          result(true)
        case "handFrontTo":
          guard let pid = call.arguments as? Int else { return result(false) }
          self?.handFront(to: pid_t(pid), tries: 20)
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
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

  /// Hands the place in front to the program `pid`, which is known to the system only a moment after its start; nothing
  /// once the person went to another program.
  private func handFront(to pid: pid_t, tries: Int) {
    guard NSApp.isActive, tries > 0 else { return }
    if let program = NSRunningApplication(processIdentifier: pid), program.isFinishedLaunching {
      if #available(macOS 14.0, *) {
        NSApp.yieldActivation(to: program)
        program.activate(from: NSRunningApplication.current, options: [.activateAllWindows])
      } else {
        program.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
      }
    }
    // Asked again until it is in front: its window may not be there yet.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.handFront(to: pid, tries: tries - 1) }
  }
}
