import AppKit
import Foundation

@MainActor
final class AccountWatch {
    private weak var store: PluginStore?
    private var logic = WatchLogic(WatchFiles.read(), at: Date().timeIntervalSince1970)
    private var timer: Timer?
    private let alerts = PluginNotifications()
    private var lastGrantRead: TimeInterval = 0
    private var lastActivation: TimeInterval = 0
    private var lastResult = "Starting"
    private let statusURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Application Support/Plugin Check/monitor.json")
    private var now: TimeInterval { Date().timeIntervalSince1970 }
    func attach(to store: PluginStore, reveal: @escaping (String?) -> Void) {
        self.store = store
        alerts.reveal = reveal
        alerts.hideNames = store.hideNames
        alerts.status = { [weak self] status in
            guard let self, let store = self.store else { return }
            if store.notificationStatus != status {
                store.notificationStatus = status
                self.record()
            }
        }
        alerts.start()
        let work = NSWorkspace.shared.notificationCenter
        work.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        work.addObserver(
            self, selector: #selector(activated(_:)), name: NSWorkspace.didActivateApplicationNotification,
            object: nil)
        if store.watching { configure(true) }
    }
    func configure(_ enabled: Bool) {
        timer?.invalidate()
        timer = nil
        if enabled {
            logic = WatchLogic(WatchFiles.read(), at: now)
            let t = Timer(timeInterval: 4, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            t.tolerance = 0.75
            RunLoop.main.add(t, forMode: .common)
            timer = t
            refreshPermission(ask: true)
            if store?.busy == false {
                store?.scan(store?.report == nil ? "start" : "watch")
            } else {
                logic.wake(at: now)
            }
        } else {
            NSApp.dockTile.badgeLabel = nil
            lastResult = "Paused"
        }
        record()
    }
    @objc private func wake() { if store?.watching == true { logic.wake(at: now) } }
    @objc private func activated(_ note: Notification) {
        guard let store, store.watching,
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        else { return }
        if app.bundleIdentifier == Bundle.main.bundleIdentifier { refreshPermission() }
        if app.bundleIdentifier == "com.openai.codex" && now - lastActivation > 120 && now - logic.lastRun > 90
        {
            lastActivation = now
            logic.wake(at: now)
        }
    }
    func hidePluginNames(_ enabled: Bool) {
        alerts.hideNames = enabled
    }
    func refreshPermission(ask: Bool = false) {
        lastGrantRead = now
        Task { await alerts.permissions(request: ask) }
    }
    private func tick() {
        guard let store, store.watching else { return }
        logic.observe(WatchFiles.read(), at: now)
        if now - lastGrantRead > 60
            || (store.notificationStatus == "Awaiting permission" && now - lastGrantRead > 8)
        {
            refreshPermission()
        }
        if logic.shouldCheck(
            at: now, busy: store.busy || store.showConfirm, fullAt: store.report?.active.fullAt)
        {
            store.scan("watch")
        }
    }
    func finished(_ report: Report?, mode: String) {
        guard let store, store.watching else { return }
        logic.finished(success: report != nil, at: now)
        guard let report else {
            lastResult = "Retry pending"
            record()
            return
        }
        let snap = report.active
        let unread = (snap.unreadCount ?? 0) + report.other.reduce(0) { $0 + ($1.unreadCount ?? 0) }
        NSApp.dockTile.badgeLabel = unread > 0 ? String(unread) : nil
        lastResult = snap.full ? "Directory checked" : "Installations checked"
        if snap.unreadCount == 0 || mode == "seen" { alerts.clear(snap.key) }
        if let summary = AlertSummary(account: snap.alias, events: report.events ?? []) {
            Task { await alerts.deliver(summary, key: snap.key) }
        }
        record()
    }
    func stop() {
        timer?.invalidate()
        timer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        lastResult = "Stopped"
        record()
    }
    private func record() {
        guard let store else { return }
        let d: [String: Any] = [
            "running": timer != nil, "notifications": store.notificationStatus, "check": lastResult,
            "time": Int(now),
        ]
        if let data = try? JSONSerialization.data(withJSONObject: d) {
            try? FileManager.default.createDirectory(
                at: statusURL.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try? data.write(to: statusURL, options: .atomic)
        }
    }
}
