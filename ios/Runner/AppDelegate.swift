import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let billieReminders = BillieReminders()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = billieReminders
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BillieReminders") {
      FlutterMethodChannel(name: "billang/reminders", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { [weak self] call, result in
          self?.billieReminders.handle(call, result: result)
        }
    }
  }
}

private final class BillieReminders: NSObject, UNUserNotificationCenterDelegate {
  private let center = UNUserNotificationCenter.current()
  private let preferences = UserDefaults.standard
  private let prefix = "billie-due:"
  private var opened = false
  private var generation = 0

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "enabled":
      let user = call.arguments as? String ?? ""
      center.getNotificationSettings { [self] settings in
        DispatchQueue.main.async {
          result(self.preferences.bool(forKey: "billie-enabled:" + user) &&
            [.authorized, .provisional].contains(settings.authorizationStatus))
        }
      }
    case "setEnabled":
      guard let args = call.arguments as? [String: Any],
            let user = args["user"] as? String, let enabled = args["enabled"] as? Bool else {
        result(FlutterError(code: "invalid_arguments", message: nil, details: nil))
        return
      }
      if !enabled {
        preferences.set(false, forKey: "billie-enabled:" + user)
        clear()
        result(false)
        return
      }
      let request = generation
      center.requestAuthorization(options: [.alert, .sound]) { [self] allowed, error in
        DispatchQueue.main.async {
          guard request == self.generation else { result(false); return }
          if let error = error {
            result(FlutterError(code: "permission", message: error.localizedDescription, details: nil))
          } else {
            self.preferences.set(allowed, forKey: "billie-enabled:" + user)
            result(allowed)
          }
        }
      }
    case "sync":
      guard let args = call.arguments as? [String: Any],
            let user = args["user"] as? String, let items = args["items"] as? [[String: Any]] else {
        result(FlutterError(code: "invalid_arguments", message: nil, details: nil))
        return
      }
      synchronize(user: user, items: items, result: result)
    case "clear":
      clear()
      result(nil)
    case "consumeTap":
      result(opened)
      opened = false
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func clear() {
    generation += 1
    opened = false
    center.removeAllPendingNotificationRequests()
    center.removeAllDeliveredNotifications()
  }

  private func synchronize(user: String, items: [[String: Any]], result: @escaping FlutterResult) {
    if preferences.string(forKey: "billie-owner") != user {
      clear()
      preferences.set(user, forKey: "billie-owner")
    }
    let expected = generation
    center.getPendingNotificationRequests { [self] pending in
      DispatchQueue.main.async {
        guard expected == self.generation else { result(nil); return }
        let desired = self.preferences.bool(forKey: "billie-enabled:" + user) ? items : []
        let keys = Set(desired.compactMap { ($0["key"] as? String).map { self.prefix + $0 } })
        self.center.removePendingNotificationRequests(withIdentifiers:
          pending.map(\.identifier).filter { $0.hasPrefix(self.prefix) && !keys.contains($0) })
        let existing = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
        let additions = DispatchGroup()
        var schedulingError: Error?
        for item in desired {
          guard let key = item["key"] as? String, let time = item["time"] as? NSNumber,
                let message = item["message"] as? String else { continue }
          let date = Date(timeIntervalSince1970: time.doubleValue / 1000)
          guard date > Date() else { continue }
          let identifier = self.prefix + key
          if existing[identifier]?.content.userInfo["time"] as? NSNumber == time &&
             existing[identifier]?.content.body == message { continue }
          let content = UNMutableNotificationContent()
          content.title = "Paalala ni Billie"
          content.body = message
          content.sound = .default
          content.userInfo = ["time": time]
          let fields = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
          let trigger = UNCalendarNotificationTrigger(dateMatching: fields, repeats: false)
          additions.enter()
          self.center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)) { error in
            DispatchQueue.main.async {
              if let error = error { schedulingError = error }
              additions.leave()
            }
          }
        }
        additions.notify(queue: .main) {
          if let error = schedulingError {
            result(FlutterError(code: "schedule", message: error.localizedDescription, details: nil))
          } else {
            result(nil)
          }
        }
      }
    }
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                              withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
    if #available(iOS 14.0, *) {
      completion([.banner, .list, .sound])
    } else {
      completion([.alert, .sound])
    }
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                              withCompletionHandler completion: @escaping () -> Void) {
    if response.notification.request.identifier.hasPrefix(prefix) {
      DispatchQueue.main.async { self.opened = true }
    }
    completion()
  }
}
