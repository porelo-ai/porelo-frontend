import Cocoa
import FlutterMacOS
import UserNotifications

/// The notification center of macOS for the interface, over the channel `porelo/notifications`: `raise` shows one and
/// answers an error where macOS refuses it, and a click calls `opened` with its id.
class DesktopNotifications: NSObject, UNUserNotificationCenterDelegate {
  private let channel: FlutterMethodChannel
  private let present: () -> Void

  /// Takes the engine's messenger and how the window comes forward, which a click asks for.
  init(messenger: FlutterBinaryMessenger, present: @escaping () -> Void) {
    channel = FlutterMethodChannel(name: "porelo/notifications", binaryMessenger: messenger)
    self.present = present
    super.init()
    UNUserNotificationCenter.current().delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "raise" else { return result(FlutterMethodNotImplemented) }
      guard let self = self, let note = call.arguments as? [String: String], let id = note["id"] else {
        return result(FlutterError(code: "unreadable", message: "a notification without an id", details: nil))
      }
      self.raise(id: id, note: note, result: result)
    }
  }

  /// Shows [note]. Only one that waits for the person asks for the permission, the first time; macOS answers later calls
  /// by itself. Any other is shown where notifications are allowed already, and is left out while nobody was asked.
  private func raise(id: String, note: [String: String], result: @escaping FlutterResult) {
    // The system answers on a thread of its own, the channel is answered on the main one.
    func answer(_ code: String, _ message: String?) {
      DispatchQueue.main.async {
        result(message.map { FlutterError(code: code, message: $0, details: nil) })
      }
    }
    let center = UNUserNotificationCenter.current()
    func show() {
      let content = UNMutableNotificationContent()
      content.title = note["title"] ?? ""
      content.body = note["body"] ?? ""
      // As the low urgency on Linux: it is listed and interrupts nobody.
      content.interruptionLevel = note["urgency"] == "finishedWell" ? .passive : .active
      center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { error in
        answer("failed", error?.localizedDescription)
      }
    }
    if note["urgency"] == "waiting" {
      center.requestAuthorization(options: [.alert]) { granted, error in
        guard granted else {
          return answer("refused", error?.localizedDescription ?? "notifications are turned off")
        }
        show()
      }
      return
    }
    center.getNotificationSettings { settings in
      switch settings.authorizationStatus {
      case .notDetermined:
        answer("unasked", nil)
      case .denied:
        answer("refused", "notifications are turned off")
      default:
        show()
      }
    }
  }

  /// Shown while the interface is in front too, as on Linux; macOS hides it otherwise.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list])
  }

  /// A click brings the window forward and opens what the notification is about; a dismissal does neither.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
      let id = response.notification.request.identifier
      DispatchQueue.main.async {
        self.present()
        self.channel.invokeMethod("opened", arguments: id)
      }
    }
    completionHandler()
  }
}
