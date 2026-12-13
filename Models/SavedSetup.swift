import Foundation

/// A portable selection. No account, date, executable code, URLs or credentials are imported.
struct SetupItem: Codable, Equatable, Identifiable {
    let id: String
    let name: String
}
struct SetupDocument: Codable, Equatable {
    let format: Int
    let plugins: [SetupItem]
    init(rows: [Listing]) {
        format = 1
        plugins = rows.filter { $0.directory && $0.active }.map { SetupItem(id: $0.id, name: $0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    var encoded: Data {
        get throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(self)
        }
    }
    static func parse(_ data: Data) throws -> SetupDocument {
        guard data.count <= 512 * 1024,
            let file = try? JSONDecoder().decode(Self.self, from: data),
            file.format == 1, (1...1000).contains(file.plugins.count),
            Set(file.plugins.map(\.id)).count == file.plugins.count,
            file.plugins.allSatisfy({ item in
                (1...200).contains(item.id.utf8.count)
                    && item.id.range(of: "^[A-Za-z0-9_~.-]+$", options: .regularExpression) != nil
                    && (1...160).contains(item.name.count)
                    && !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && item.name.rangeOfCharacter(from: .controlCharacters) == nil
                    && item.name.range(of: "[\\u202A-\\u202E\\u2066-\\u2069]", options: .regularExpression)
                        == nil
            })
        else { throw SetupError.invalid }
        return file
    }
}
enum SetupError: LocalizedError {
    case invalid, full
    var errorDescription: String? {
        switch self {
        case .invalid:
            return "Choose a Plugin Check setup with valid names and unique plugin IDs, up to 512 KB."
        case .full: return "You have 40 saved setups. Export or remove one before saving another."
        }
    }
}
struct SavedSetup: Codable, Identifiable, Equatable {
    let id: UUID
    let title: String
    let saved: Date
    let document: SetupDocument
    init(_ document: SetupDocument, title: String, saved: Date = Date()) {
        self.document = document
        self.title = title
        self.saved = saved
        id = UUID()
    }
}

/// Only verified, current account records can land in the selectable group.
/// Imported names never supply a package name, an installation policy or a URL.
struct MatchPlan {
    let installed, eligible, manual, restricted: [Listing]
    let unmatched: [SetupItem]
    var total: Int { installed.count + eligible.count + manual.count + restricted.count + unmatched.count }
    var remaining: Int { total - installed.count }
    init(document: SetupDocument, rows: [Listing]) {
        let catalog = Dictionary(uniqueKeysWithValues: rows.filter(\.directory).map { ($0.id, $0) })
        var installed = [Listing]()
        var eligible = [Listing]()
        var manual = [Listing]()
        var restricted = [Listing]()
        var unmatched = [SetupItem]()
        for entry in document.plugins {
            guard let row = catalog[entry.id], row.name == entry.name else {
                unmatched.append(entry)
                continue
            }
            if row.active {
                installed.append(row)
            } else if row.state == "Available" && row.batch && !row.duplicate {
                eligible.append(row)
            } else if row.state == "Available" {
                manual.append(row)
            } else {
                restricted.append(row)
            }
        }
        self.installed = installed
        self.eligible = eligible
        self.manual = manual
        self.restricted = restricted
        self.unmatched = unmatched
    }
}

enum InventoryExport {
    static func csv(_ rows: [Listing]) -> Data {
        func field(_ value: String) -> String {
            let text = value.components(separatedBy: .newlines).joined(separator: " ")
            let first = text.trimmingCharacters(in: .whitespacesAndNewlines).first
            let prefix = (first.map { "=+-@".contains($0) } ?? false) || text.hasPrefix("\t") ? "'" : ""
            return "\"" + prefix + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["Plugin,Source,Status,Local version,Catalog version,Setup,Web check"]
        for r in rows {
            lines.append(
                [
                    r.name, r.source, r.statusText, r.local ?? "", r.version ?? "", r.detail?.summary ?? "",
                    r.audit?.date ?? "",
                ].map(field).joined(separator: ","))
        }
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
    }
}
