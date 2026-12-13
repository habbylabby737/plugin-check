import AppKit
import SwiftUI

@MainActor
final class PluginStore: ObservableObject {
    @Published var report: Report?
    @Published var section: SectionID = .overview
    @Published var query = ""
    @Published var filter: CatalogFilter = .all
    @Published var revealIdentity = false
    @Published var setups: [SavedSetup] = []
    @Published var selectedSetup: UUID?
    @Published var namingSetup = false
    @Published var showDemo = false
    @Published var focusSearch = UUID()
    @Published var busy = false
    @Published var operation = ""
    @Published var notice = ""
    @Published var failed = false
    @Published var showConfirm = false
    @Published var selected = Set<String>()
    @Published var picks = Set<String>()
    @Published var otherID = ""
    @Published var showHelp = false
    @Published var inspecting: Listing?
    @Published var notificationStatus = "Checking permissions"
    @Published var watching = true
    @Published var showWatch = false
    weak var monitor: AccountWatch?
    weak var menuAccess: MenuAccess?
    @Published var showMenu = false
    @Published var hideNames = false
    func setHideNames(_ on: Bool) {
        hideNames = on
        guard !demo else { return }
        UserDefaults.standard.set(on, forKey: "hideNotificationNames")
        monitor?.hidePluginNames(on)
    }
    var example: Bool { demo && report?.active.key == "sample-a" }
    func setMenu(_ on: Bool) {
        guard !demo else { return }
        showMenu = on
        UserDefaults.standard.set(on, forKey: "menuAccess")
        menuAccess?.show(on)
    }
    let demo: Bool
    init(_ sample: Report? = nil) {
        demo = sample != nil
        report = sample
        if !demo {
            showMenu = UserDefaults.standard.bool(forKey: "menuAccess")
            hideNames = UserDefaults.standard.bool(forKey: "hideNotificationNames")
            watching = !UserDefaults.standard.bool(forKey: "pauseAutomaticChecks")
        }
        if demo {
            notificationStatus = "Demo only"
            if let second = sample?.other.first {
                let deck = SavedSetup(
                    SetupDocument(rows: second.rows), title: "Studio essentials",
                    saved: Date(timeIntervalSince1970: second.checkedAt))
                setups = [deck]
                selectedSetup = deck.id
                picks = Set(deck.document.plugins.prefix(5).map(\.id))
            }
        } else if let data = UserDefaults.standard.data(forKey: "savedSetups"),
            let saved = try? JSONDecoder().decode([SavedSetup].self, from: data)
        {
            setups = saved
            selectedSetup = saved.first?.id
        }
        if !demo { picks = Set(UserDefaults.standard.stringArray(forKey: "sharedPicks") ?? []) }
    }
    func setMonitoring(_ flag: Bool) {
        watching = flag
        guard !demo else { return }
        UserDefaults.standard.set(!flag, forKey: "pauseAutomaticChecks")
        monitor?.configure(flag)
    }
    func showAlert(key: String?) {
        if let key, let r = report, r.active.key != key && r.other.contains(where: { $0.key == key }) {
            otherID = key
            choose(.compare)
            notice = "This alert is for the saved account. Switch accounts in ChatGPT to review its changes."
        } else {
            choose(.changes)
        }
    }
    var other: Snapshot? { report?.other.first(where: { $0.key == otherID }) ?? report?.other.first }
    var otherRows: [String: Listing] {
        Dictionary(uniqueKeysWithValues: (other?.rows ?? []).map { ($0.id, $0) })
    }
    var all: [Listing] { report?.active.rows ?? [] }
    var selectedRows: [Listing] { all.filter { $0.batch && selected.contains($0.id) } }
    var currentRows: [Listing] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = q.isEmpty ? rows(section) : all.filter { $0.matches(q) }
        let current = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let comparison = otherRows
        return base.filter { row in
            if !q.isEmpty { return true }
            switch filter {
            case .all: return true
            case .included: return row.included
            case .apps: return (row.detail?.apps ?? 0) > 0
            case .skills: return row.batch
            case .new: return row.newlySeen
            case .missing:
                if section == .compare {
                    return comparison[row.id]?.active == true && current[row.id]?.active != true
                }
                if section == .picks { return current[row.id]?.active != true }
                return row.missing
            case .different:
                let left = current[row.id]
                let right = comparison[row.id]
                return left?.state != right?.state || left?.local != right?.local
            }
        }.sorted { a, b in
            let left = (a.needsAttention ? 0 : 1, picks.contains(a.id) ? 0 : 1, a.name.lowercased())
            let right = (b.needsAttention ? 0 : 1, picks.contains(b.id) ? 0 : 1, b.name.lowercased())
            return left < right
        }
    }
    func rows(_ group: SectionID) -> [Listing] {
        switch group {
        case .overview, .sets, .history: return []
        case .installed: return all.filter { $0.directory && $0.state == "Installed" }
        case .available: return all.filter { $0.directory && $0.state == "Available" }
        case .local: return all.filter { !$0.directory }
        case .other:
            return all.filter { $0.directory && !["Available", "Installed", "Not listed"].contains($0.state) }
        case .changes: return all.filter { !$0.notes.isEmpty || $0.needsAttention }
        case .all: return all.filter { $0.directory && $0.state != "Not listed" }
        case .picks:
            let keys = Set(all.map(\.id))
            return all.filter { picks.contains($0.id) }
                + (other?.rows.filter { picks.contains($0.id) && !keys.contains($0.id) } ?? [])
        case .compare:
            guard let other else { return [] }
            let keys = Set(all.map(\.id))
            return (all + other.rows.filter { !keys.contains($0.id) }).filter { $0.directory }
        }
    }
    func choose(_ s: SectionID, filter f: CatalogFilter = .all) {
        query = ""
        section = s
        filter = f
    }
    var snapshot: SavedSetup? { setups.first { $0.id == selectedSetup } ?? setups.first }
    var preparing: Bool { report?.active.preparing == true }
    var usable: Bool { report != nil && !failed && !preparing && !busy }
    var history: [Change] { report?.active.history ?? [] }
    func select(_ choices: [Listing]) {
        guard usable else { return }
        let ids = Set(choices.map(\.id))
        selected = Set(all.filter { $0.batch && $0.state == "Available" && ids.contains($0.id) }.map(\.id))
    }
    func review(_ choices: [Listing]) {
        select(choices)
        showConfirm = usable && !selectedRows.isEmpty
    }
    func storeSetup(_ document: SetupDocument, title: String) throws {
        guard setups.count < 40 else { throw SetupError.full }
        guard !document.plugins.isEmpty else { throw SetupError.invalid }
        let safe = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        let item = SavedSetup(document, title: safe.isEmpty ? "Saved setup" : safe)
        setups.insert(item, at: 0)
        selectedSetup = item.id
        persistSetups()
        choose(.sets)
    }
    func remove(_ item: SavedSetup) {
        setups.removeAll { $0.id == item.id }
        selectedSetup = setups.first?.id
        persistSetups()
    }
    private func persistSetups() {
        if !demo, let data = try? JSONEncoder().encode(setups) {
            UserDefaults.standard.set(data, forKey: "savedSetups")
        }
    }
    func star(_ row: Listing) {
        if picks.contains(row.id) { picks.remove(row.id) } else { picks.insert(row.id) }
        if !demo { UserDefaults.standard.set(Array(picks), forKey: "sharedPicks") }
    }
    func bookmarkInstalled() {
        picks.formUnion(rows(.installed).map(\.id))
        if !demo { UserDefaults.standard.set(Array(picks), forKey: "sharedPicks") }
    }
    func toggle(_ r: Listing) {
        guard r.batch else { return }
        if selected.contains(r.id) { selected.remove(r.id) } else { selected.insert(r.id) }
    }
    func scan(_ mode: String) {
        guard !busy && !demo else { return }
        let auto = mode == "watch" || mode == "confirm" || mode == "start"
        let key = report?.active.key ?? ""
        let ids = mode == "install" ? selectedRows.map(\.id) : []
        if mode == "install" && (ids.isEmpty || !usable) { return }
        busy = true
        if !auto || failed { notice = "" }
        failed = false
        operation =
            mode == "install"
            ? "Installing \(ids.count) selected. Keep this account active…"
            : mode == "full"
                ? "Checking the full directory. Usually 1–2 minutes…"
                : mode == "confirm"
                    ? (preparing
                        ? "Installed list ready. Loading the full catalog…"
                        : "Verifying changes with the full catalog…")
                    : mode == "seen"
                        ? "Saving reviewed changes…"
                        : mode == "watch"
                            ? "Checking the active account. Switches trigger a full scan…"
                            : "Checking Codex. A new account’s first scan can take 1–2 minutes…"
        Task {
            do {
                let result = try await Task.detached(priority: auto ? .utility : .userInitiated) {
                    try ReadCatalog.run(mode == "confirm" ? "full" : mode, key: key, ids: ids)
                }.value
                let changed = key != "" && result.active.key != key
                let first = report == nil
                let initialCatalog = preparing && mode == "confirm"
                report = result
                if let inspecting {
                    self.inspecting =
                        changed ? nil : result.active.rows.first(where: { $0.id == inspecting.id })
                }
                if changed || !auto {
                    selected.removeAll()
                    showConfirm = false
                } else {
                    selected.formIntersection(result.active.rows.filter(\.batch).map(\.id))
                }
                if changed {
                    revealIdentity = false
                    namingSetup = false
                    otherID = key
                    choose((result.active.unreadCount ?? 0) > 0 ? .changes : .compare)
                    notice =
                        "Switched to \(result.active.alias). Compare shows the previous account’s last scan."
                } else if mode == "start" && result.active.preparing == true {
                    choose(.installed)
                } else if initialCatalog && section == .installed && query.isEmpty && inspecting == nil {
                    choose(.overview)
                } else if mode == "install" {
                    notice = result.message
                } else if mode == "full" && rows(.changes).isEmpty {
                    notice = "Full scan complete. No changes since your last check."
                } else if mode != "seen" && (!auto || first) && !rows(.changes).isEmpty {
                    choose(.changes)
                }
                if !(result.events ?? []).isEmpty && !changed {
                    notice = "Plugin changes found for \(result.active.alias). See Changes for details."
                }
                busy = false
                if result.active.preparing == true {
                    scan("confirm")
                    return
                }
                monitor?.finished(result, mode: mode)
                if watching && result.active.needsFull == true && mode != "seen" {
                    scan("confirm")
                }
            } catch {
                busy = false
                failed = true
                notice = error.localizedDescription + (watching ? " Monitoring will retry." : "")
                selected.removeAll()
                showConfirm = false
                monitor?.finished(nil, mode: mode)
            }
        }
    }
    func open(_ r: Listing) {
        guard !demo, let url = r.page else { return }
        if !NSWorkspace.shared.open(url) { notice = "Couldn’t open ChatGPT. Check your default browser." }
    }
}
