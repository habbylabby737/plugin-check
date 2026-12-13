import CryptoKit
import Foundation

struct ListingDetails: Decodable {
    let link, detailVersion: String?
    let apps, hooks, tasks, templates, servers, skills: Int
    var summary: String {
        let fields = [
            (apps, "app"), (skills, "skill"), (servers, "server"), (hooks, "hook"), (tasks, "task"),
            (templates, "template"),
        ]
        return fields.compactMap { n, word in n > 0 ? "\(n) \(word)" + (n == 1 ? "" : "s") : nil }
            .joined(separator: " · ")
    }
}

/// A dated observation of a particular page, separate from Codex's installation state.
struct PageAudit: Decodable {
    let date, pageVersion: String
    let openInApp: Bool
    static let records: [String: PageAudit] = {
        guard let url = Bundle.main.url(forResource: "web-checks", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let map = try? JSONDecoder().decode([String: PageAudit].self, from: data)
        else { return [:] }
        return map
    }()
    static func fingerprint(_ row: Listing) -> String? {
        guard row.directory, let url = row.suppliedPage else { return nil }
        let parts = [row.id, row.slug, row.name, url.absoluteString]
        guard parts.allSatisfy({ !$0.contains("\n") && !$0.contains("\r") }) else { return nil }
        let digest = SHA256.hash(data: Data(parts.joined(separator: "\n").utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
struct Listing: Identifiable, Decodable {
    let id, slug, name, info, source, state: String
    let version, local, policy: String?
    let installed, enabled, batch, duplicate: Bool
    let detail: ListingDetails?
    let notes: [String]
    var directory: Bool { source == "Directory" }
    var included: Bool {
        directory && installed && enabled && state == "Installed" && policy == "INSTALLED_BY_DEFAULT"
    }
    var statusText: String { included ? "Installed by default" : state }
    var suppliedPage: URL? {
        guard let value = detail?.link, let url = URL(string: value),
            url.scheme == "https", url.host == "chatgpt.com", url.user == nil, url.password == nil,
            url.port == nil, url.pathComponents.count == 3, url.pathComponents[1] == "plugins",
            url.query == nil, url.fragment == nil, url.lastPathComponent != ".", url.lastPathComponent != "..",
            value.range(of: "^https://chatgpt[.]com/plugins/[a-zA-Z0-9_~.-]+$", options: .regularExpression)
                != nil
        else { return nil }
        return url
    }
    var audit: PageAudit? {
        guard let key = PageAudit.fingerprint(self) else { return nil }
        return PageAudit.records[key]
    }
    var page: URL? {
        guard let check = audit, let url = suppliedPage else { return nil }
        return check.openInApp ? URL(string: url.absoluteString + "?open_in_app=") : url
    }
    var versionNote: String? {
        if let found = detail?.detailVersion, found != version {
            return "Codex’s separate detail record showed " + found + "."
        }
        if let check = audit, let version, check.pageVersion != version {
            return "The public page showed " + check.pageVersion + " on " + check.date + "."
        }
        return nil
    }
    var active: Bool { installed && enabled && state == "Installed" }
    var missing: Bool { !installed && notes.contains("Was installed") && state != "Check removal" }
    var newlySeen: Bool { notes.contains("New to you") && state != "Not listed" }
    var shortVersion: String { local ?? version ?? "" }
    var setup: String {
        guard let d = detail else { return source }
        if d.hooks + d.tasks > 0 { return "Review setup" }
        if d.apps == 1 && d.skills == 1 && d.servers == 0 && (local ?? version ?? "").count <= 6 {
            return d.summary
        }
        if d.apps > 0 { return d.apps == 1 ? "1 app" : "\(d.apps) apps" }
        if d.servers > 0 { return d.servers == 1 ? "1 server" : "\(d.servers) servers" }
        if d.skills > 0 { return d.skills == 1 ? "1 skill" : "\(d.skills) skills" }
        return source
    }
    var searchText: String {
        [name, slug, id, info, statusText, setup, notes.joined(separator: " ")].joined(separator: " ")
    }
    func matches(_ search: String) -> Bool {
        // Every row has already passed the exact OpenAI publisher check.
        let words = search.split(whereSeparator: { $0.isWhitespace })
        if let first = words.first, ["openai", "publisher:openai"].contains(first.lowercased()) {
            return words.dropFirst().allSatisfy { searchText.localizedCaseInsensitiveContains(String($0)) }
        }
        return searchText.localizedCaseInsensitiveContains(search)
    }
    var needsAttention: Bool {
        state == "Check removal" || notes.contains("Was installed") || state == "Disabled"
    }
}
struct Snapshot: Decodable {
    let key, alias: String
    let checkedAt, fullAt: Double
    let full: Bool
    let catalogSize: Int
    let unreadCount: Int?
    let needsFull: Bool?
    let rows: [Listing]
    let history: [Change]?
    let preparing: Bool?
    var time: String { Date(timeIntervalSince1970: checkedAt).formatted(date: .abbreviated, time: .shortened) }
    var refreshed: String {
        Date(timeIntervalSince1970: fullAt).formatted(date: .abbreviated, time: .shortened)
    }
}
struct Report: Decodable {
    let email, workspace, message: String
    let active: Snapshot
    let other: [Snapshot]
    let events: [PluginEvent]?
    let switched: Bool?
}
struct Failure: Decodable { let error: String }
struct Change: Decodable {
    let id, name, kind: String
    let at: Double
    let before, after: String?
    var label: String {
        switch kind {
        case "version": return "Catalog version changed"
        case "missing": return "No longer installed"
        case "unlisted": return "Left the catalog"
        case "new": return "New to this account"
        case "added": return "Installed"
        case "returned": return "Back in the catalog"
        case "enabled": return "Enabled"
        case "disabled": return "Disabled"
        default: return "Changed"
        }
    }
}
enum SectionID: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case available = "Available"
    case installed = "Installed"
    case changes = "Changes"
    case picks = "Keep on both"
    case compare = "Compare"
    case other = "Other status"
    case local = "On this Mac"
    case all = "All plugins"
    case sets = "Saved setups"
    case history = "History"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .available: "plus.circle"
        case .installed: "checkmark.circle"
        case .changes: "bell"
        case .picks: "star"
        case .compare: "rectangle.split.2x1"
        case .other: "info.circle"
        case .local: "desktopcomputer"
        case .all: "square.stack.3d.up"
        case .sets: "square.and.arrow.down.on.square"
        case .history: "clock.arrow.circlepath"
        }
    }
}
enum CatalogFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case skills = "Skills only"
    case apps = "With apps"
    case included = "Defaults"
    case missing = "Missing"
    case new = "New"
    case different = "Differences"
    var id: String { rawValue }
}
