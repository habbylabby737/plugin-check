import AppKit
import Foundation
import UserNotifications

@MainActor
final class PluginNotifications: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    var reveal: ((String?) -> Void)?
    var status: ((String) -> Void)?
    private var prompted = false
    var hideNames = false
    private var queued: [String: AlertSummary] = [:]
    func start() { center.delegate = self }
    func permissions(request: Bool = false) async {
        var settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined && request && !prompted {
            prompted = true
            status?("Awaiting permission")
            do {
                _ = try await center.requestAuthorization(options: [.alert, .badge])
                settings = await center.notificationSettings()
            } catch {
                status?("Permission needed")
                prompted = false
                return
            }
        }
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            status?(settings.alertSetting == .enabled ? "Alerts on" : "Check alert settings")
            let pending = queued
            for (key, summary) in pending { await send(summary, key: key) }
        case .notDetermined: status?(prompted ? "Awaiting permission" : "Permission needed")
        default: status?("Alerts off in macOS")
        }
    }
    func deliver(_ summary: AlertSummary, key: String) async {
        queued[key] = summary
        await permissions()
    }
    private func send(_ summary: AlertSummary, key: String) async {
        let content = UNMutableNotificationContent()
        content.title = summary.title
        content.body = summary.body(hideNames: hideNames)
        content.threadIdentifier = "plugin-check." + key
        content.userInfo = ["key": key]
        let request = UNNotificationRequest(identifier: "plugin-check." + key, content: content, trigger: nil)
        do {
            try await center.add(request)
            queued[key] = nil
        } catch { status?("Notification paused") }
    }
    func clear(_ key: String) {
        queued[key] = nil
        center.removeDeliveredNotifications(withIdentifiers: ["plugin-check." + key])
    }
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let key = response.notification.request.content.userInfo["key"] as? String
        Task { @MainActor in
            self.reveal?(key)
            completionHandler()
        }
    }
}
