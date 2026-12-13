import AppKit
import SwiftUI

/// Render the same SwiftUI views used by the app, without opening an interactive window.
@MainActor enum Preview {
    static func run(_ store: PluginStore, folder: String) throws {
        let target = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let directory = store.rows(.all)
        let web = directory.compactMap(\.page)
        print(
            "Pages \(web.count) • details \(directory.count-web.count) • version notes \(directory.compactMap(\.versionNote).count)"
        )
        guard !directory.isEmpty, store.demo else { throw SetupError.invalid }
        if let first = store.rows(.available).first(where: { $0.batch }) {
            store.toggle(first)
            precondition(store.selectedRows.count == 1)
            store.toggle(first)
            store.star(first)
            store.star(first)
        }
        let document = SetupDocument(rows: directory)
        if !document.plugins.isEmpty {
            let restored = try SetupDocument.parse(document.encoded)
            precondition(restored == document)
            let plan = MatchPlan(document: restored, rows: store.all)
            precondition(plan.remaining == 0 && plan.installed.count == store.rows(.installed).count)
        }
        for (section, file, dark) in [
            (SectionID.overview, "overview", true), (.overview, "day", false), (.available, "available", false),
            (.installed, "installed", true), (.compare, "compare", false), (.sets, "setups", true),
            (.history, "history", false), (.changes, "changes", true), (.local, "local", false),
            (.other, "other", false), (.installed, "search", true), (.overview, "compact", false),
        ] {
            store.choose(section)
            if file == "search" { store.query = "Video Understanding" }
            if section == .compare { store.filter = .different }
            if section == .sets, let saved = store.snapshot {
                let plan = MatchPlan(document: saved.document, rows: store.all)
                store.select(plan.eligible)
                precondition(store.selectedRows.count == plan.eligible.count)
            } else {
                store.selected.removeAll()
            }
            let compact = file == "compact"
            try render(
                ContentView(store: store).frame(width: compact ? 974 : 1100, height: compact ? 668 : 768),
                to: target, file: file, dark: dark)
        }
        if let row = directory.first(where: { $0.slug == "video-tool" }) ?? directory.first {
            try render(ListingInfo(row: row).background(Color.surface), to: target, file: "detail", dark: true)
        }
        try render(
            WatchSettings(store: store).background(Color.surface), to: target, file: "settings", dark: false)
        try render(HelpView().background(Color.surface), to: target, file: "help", dark: false)
        print("Offscreen views rendered")
    }
    static func render<V: View>(_ view: V, to target: URL, file: String, dark: Bool) throws {
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.095))
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw SetupError.invalid
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw SetupError.invalid }
        try data.write(to: target.appendingPathComponent(file + ".png"))
    }
}
