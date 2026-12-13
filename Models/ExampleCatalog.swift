import Foundation

/// Real plugin names, fictional account states. No live requests, history or account identifiers.
enum ExampleCatalog {
    static func make(now: Date = Date()) -> Report {
        let examples: [(String, String, String)] = [
            ("Capture", "capture", "Record your screen and edit short clips."),
            ("Build Web Apps", "build-web-apps", "Create and refine web interfaces."),
            ("Data", "data-analytics", "Explore datasets and answer questions."),
            ("Demo Videos", "demo-videos", "Turn product workflows into short walkthroughs."),
            ("Creative Production", "creative-production", "Plan and produce creative assets."),
            ("Google Calendar", "google-calendar", "Check schedules and availability."),
            ("SVG & 3D Design", "svg-design", "Design and inspect visual assets."),
            ("GitHub", "github", "Work with repositories and pull requests."),
            ("Plugin Creator", "plugin-creator", "Build and update custom plugins."),
            ("Google Drive", "google-drive", "Work with shared documents."),
            ("OpenAI Developers", "openai-developers", "Browse developer resources."),
            ("Build macOS Apps", "build-macos-apps", "Build and test native Mac software."),
            ("Accounting", "accounting", "Review financial reports."),
            ("Outlook Email", "outlook-email", "Manage an Outlook mailbox."),
            ("Sales", "sales", "Prepare account research."),
            ("Game Studio", "game-studio", "Prototype and playtest a game."),
            ("WebMCP", "webmcp", "Add tools to a web application."),
            ("BigQuery", "bigquery", "Explore a connected data warehouse."),
            ("Company Knowledge", "company-knowledge", "Search across workspace tools."),
            ("Computer Use", "computer-use", "Interact with desktop applications."),
            ("Documents", "documents", "Create documents and review their layout."),
        ]
        func rows(_ second: Bool) -> [Listing] {
            let selected =
                second
                ? Set([0, 1, 2, 3, 5, 6, 8, 9, 11, 16, 17, 19, 20])
                : Set([0, 1, 2, 4, 6, 7, 8, 9, 10, 11, 15, 19, 20])
            return examples.enumerated().map { n, item in
                let local = n >= 19
                let active = selected.contains(n)
                let state = active ? "Installed" : n >= 17 ? "Plan restricted" : "Available"
                let skill = [1, 3, 6, 12, 14, 15, 16].contains(n)
                let v = n == 2 ? "1.4.0" : "1.0.\(n)"
                let detail = ListingDetails(
                    link: nil, detailVersion: nil, apps: skill ? 0 : 1, hooks: 0, tasks: 0, templates: 0,
                    servers: 0, skills: skill ? 2 : 1)
                let notes: [Int: [String]] = [
                    2: ["Version changed"], 3: ["Was installed"], 5: ["New to you"], 16: ["New to you"],
                ]
                return Listing(
                    id: "sample-\(n)", slug: item.1, name: item.0, info: item.2,
                    source: local ? "Desktop" : "Directory",
                    state: state, version: v, local: active ? v : nil,
                    policy: n == 8 ? "INSTALLED_BY_DEFAULT" : "AVAILABLE",
                    installed: active, enabled: active, batch: skill && state == "Available", duplicate: false,
                    detail: detail, notes: second ? [] : (notes[n] ?? []))
            }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        let time = now.timeIntervalSince1970
        let history = [
            (3, "missing", 60.0), (5, "new", 120.0), (16, "new", 130.0), (2, "version", 7200.0),
            (8, "added", 86400.0), (10, "added", 92000.0),
        ].map { n, k, age in
            Change(
                id: "sample-\(n)", name: examples[n].0, kind: k, at: time - age,
                before: k == "version" ? "1.3.0" : nil, after: k == "version" ? "1.4.0" : nil)
        }
        let first = Snapshot(
            key: "sample-a", alias: "Personal", checkedAt: time, fullAt: time, full: true, catalogSize: 19,
            unreadCount: 3, needsFull: false, rows: rows(false), history: history, preparing: false)
        let second = Snapshot(
            key: "sample-b", alias: "Studio", checkedAt: time - 3600, fullAt: time - 3600, full: true,
            catalogSize: 19, unreadCount: 0, needsFull: false, rows: rows(true), history: [], preparing: false)
        return Report(
            email: "Demo account", workspace: "", message: "", active: first, other: [second], events: [],
            switched: false)
    }
}
