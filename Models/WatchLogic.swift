import Foundation

struct PluginEvent: Decodable {
    let id, name, kind: String
}
struct AlertSummary: Equatable {
    let title: String
    let text: String
    func body(hideNames: Bool) -> String {
        hideNames ? "Open Plugin Check to review the changes." : text
    }
    init?(account: String, events: [PluginEvent]) {
        let kinds = [
            ("missing", "No longer installed"), ("unlisted", "No longer listed"),
            ("new", "New to this account"),
        ]
        var lines = [String]()
        for (kind, label) in kinds {
            let names = events.filter { $0.kind == kind }.map {
                $0.name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            }
            guard !names.isEmpty else { continue }
            let clips = names.prefix(3).map { $0.count > 46 ? String($0.prefix(43)) + "…" : $0 }
            let plus = names.count > 3 ? " and \(names.count-3) more" : ""
            lines.append(label + " · " + clips.joined(separator: ", ") + plus)
        }
        guard !lines.isEmpty else { return nil }
        title = "\(account) · \(events.count) plugin change" + (events.count == 1 ? "" : "s")
        text = lines.joined(separator: "\n")
    }
}

// Only stat metadata is compared. No authentication file or plugin contents are opened here.
struct WatchFiles: Equatable {
    let login: String, plugins: String
    static func read(
        in home: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    ) -> WatchFiles {
        func stamp(_ path: String) -> String {
            let location = home.appendingPathComponent(path)
            guard let a = try? FileManager.default.attributesOfItem(atPath: location.path) else { return "" }
            let id = (a[.systemFileNumber] as? NSNumber)?.stringValue ?? ""
            let updated = (a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(id)-\(updated)"
        }
        let plugins = [
            "plugins/cache/openai-curated-remote", "plugins/cache/openai-bundled",
            "plugins/cache/openai-primary-runtime",
        ].map(stamp).joined(separator: "|")
        return .init(login: stamp("auth.json"), plugins: plugins)
    }
}

struct WatchLogic {
    var last: WatchFiles
    var lastRun: TimeInterval
    var due: TimeInterval?
    var failures = 0
    init(_ files: WatchFiles, at now: TimeInterval) {
        last = files
        lastRun = now
    }
    mutating func observe(_ files: WatchFiles, at now: TimeInterval) {
        if files != last {
            let userChanged = files.login != last.login
            last = files
            // Let replacement, sign-out and sign-in finish before reading the account.
            due = now + (userChanged ? 4 : 8)
        }
    }
    mutating func wake(at now: TimeInterval) { due = now + 5 }
    mutating func shouldCheck(at now: TimeInterval, busy: Bool, fullAt: TimeInterval?) -> Bool {
        guard !busy else { return false }
        if let due {
            guard now >= due else { return false }
        } else {
            let fallback: TimeInterval = last.login.isEmpty ? 120 : 900
            guard now - lastRun >= fallback || (fullAt.map { now - $0 >= 86400 } ?? false) else { return false }
        }
        lastRun = now
        due = nil
        return true
    }
    mutating func finished(success: Bool, at now: TimeInterval) {
        lastRun = now
        if success {
            failures = 0
        } else {
            failures = min(failures + 1, 5)
            let retry: [Double] = [0, 15, 60, 180, 450, 900]
            due = min(due ?? .greatestFiniteMagnitude, now + retry[failures])
        }
    }
}
