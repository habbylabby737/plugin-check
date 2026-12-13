import AppKit
import SwiftUI
import UserNotifications

/// Offscreen store tests. The sample store cannot call the CLI or deliver an alert.
@main struct UIProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let fixture = ExampleCatalog.make()
        let store = PluginStore(fixture)
        precondition(store.demo && store.example && !store.revealIdentity)
        precondition(store.section == .overview && store.rows(.installed).count == 11)
        store.choose(.installed, filter: .included)
        precondition(store.currentRows.count == 1 && store.currentRows[0].included)
        store.choose(.compare, filter: .missing)
        precondition(store.currentRows.count == 4)
        store.select(store.currentRows)
        precondition(store.selectedRows.count == 2)
        store.showConfirm = true
        store.scan("install")
        precondition(store.report?.active.key == fixture.active.key && !store.busy)
        store.showConfirm = false
        store.selected.removeAll()
        store.query = "  oPeNAI "
        precondition(store.currentRows.count == store.all.count)
        store.query = "OpenAI Capture"
        precondition(store.currentRows.map(\.name) == ["Capture"])
        store.query = "publisher:openai developers"
        precondition(store.currentRows.map(\.name) == ["OpenAI Developers"])
        store.setHideNames(true)
        precondition(store.hideNames)
        store.query = "capture"
        precondition(store.currentRows.count == 1)
        let captured = store.currentRows[0]
        let starred = store.picks.contains(captured.id)
        store.star(captured)
        precondition(store.picks.contains(captured.id) != starred)
        store.star(captured)
        store.choose(.picks)
        store.bookmarkInstalled()
        precondition(store.rows(.installed).allSatisfy { store.picks.contains($0.id) })
        try store.storeSetup(SetupDocument(rows: store.all), title: "Backup")
        precondition(store.section == .sets && store.setups.count == 2 && store.snapshot?.title == "Backup")
        store.remove(store.snapshot!)
        precondition(store.setups.count == 1)
        store.showAlert(key: fixture.active.key)
        precondition(store.section == .changes && store.rows(.changes).count == 4)
        store.showAlert(key: fixture.other[0].key)
        precondition(store.section == .compare)
        store.setMonitoring(false)
        precondition(!store.watching)
        store.setMonitoring(true)
        precondition(store.watching)
        let summary = AlertSummary(
            account: "Account 1", events: [.init(id: "a", name: "Sample", kind: "missing")])!
        let content = UNMutableNotificationContent()
        content.title = summary.title
        content.body = summary.text
        let request = UNNotificationRequest(identifier: "test", content: content, trigger: nil)
        precondition(request.content.title.contains("Account 1") && request.content.body.contains("Sample"))
        print(
            "Filters, switching views, safe demo, eligible selection, setups, alert routing and notification construction passed."
        )
    }
}
