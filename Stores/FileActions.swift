import AppKit
import UniformTypeIdentifiers

@MainActor
extension PluginStore {
    func importSetup() {
        guard !demo else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a Plugin Check setup. This only imports plugin names and IDs."
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard info.isRegularFile == true, (info.fileSize ?? Int.max) <= 524288 else {
                throw SetupError.invalid
            }
            let file = try SetupDocument.parse(Data(contentsOf: url))
            try storeSetup(file, title: "Imported setup")
            notice = "Saved locally. Review the matches below. No plugins were installed."
        } catch { notice = error.localizedDescription }
    }
    func export(_ item: SavedSetup) {
        guard !demo else { return }
        do {
            try save(
                try item.document.encoded, as: "Plugin Check setup.json", type: .json,
                note: "Includes plugin names and IDs. Excludes account labels, login details and history.")
        } catch { notice = error.localizedDescription }
    }
    func exportCatalog() {
        guard !demo, let current = report else { return }
        do {
            try save(
                InventoryExport.csv(current.active.rows), as: "Plugin Check inventory.csv",
                type: .commaSeparatedText,
                note:
                    "Includes plugin names, versions and installation status. No account names or email addresses."
            )
        } catch { notice = error.localizedDescription }
    }
    private func save(_ data: Data, as name: String, type: UTType, note: String) throws {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.message = note
        panel.allowedContentTypes = [type]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try data.write(to: url, options: .atomic)
        notice = "Saved " + url.lastPathComponent
    }
}
