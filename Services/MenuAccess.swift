import AppKit

/// The optional menu never includes an email or a workspace name.
@MainActor
final class MenuAccess: NSObject, NSMenuDelegate {
    private weak var store: PluginStore?
    private var reveal: ((SectionID) -> Void)?
    private var item: NSStatusItem?
    func bind(_ store: PluginStore, reveal: @escaping (SectionID) -> Void) {
        self.store = store
        self.reveal = reveal
        store.menuAccess = self
        show(store.showMenu)
    }
    func show(_ visible: Bool) {
        if !visible, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
            return
        }
        guard visible, item == nil else { return }
        let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        icon.button?.image = NSImage(
            systemSymbolName: "checkmark.square", accessibilityDescription: "Plugin Check")
        icon.button?.toolTip = "Plugin Check"
        let menu = NSMenu()
        menu.delegate = self
        icon.menu = menu
        item = icon
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let store else { return }
        menu.removeAllItems()
        menu.autoenablesItems = false
        func entry(_ title: String, _ action: Selector?, enabled: Bool = true) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.isEnabled = enabled && action != nil
            menu.addItem(item)
        }
        if let account = store.report?.active {
            entry(account.alias + " · \(store.rows(.installed).count) installed", nil)
            entry("Checked " + account.time, nil)
        } else {
            entry("Plugin Check", nil)
        }
        if store.failed {
            entry("Check failed · See overview", nil)
        } else if store.busy {
            entry("Checking…", nil)
        } else {
            entry(store.watching ? "Monitoring on" : "Monitoring paused", nil)
        }
        menu.addItem(.separator())
        entry("Open Plugin Check", #selector(openApp))
        entry("Review changes (\(store.rows(.changes).count))", #selector(changes))
        entry("Compare accounts", #selector(compare))
        entry("Saved setups", #selector(setups))
        menu.addItem(.separator())
        entry("Check now", #selector(check), enabled: !store.busy)
        entry("Find new plugins", #selector(refresh), enabled: !store.busy)
        entry("Automatic checks…", #selector(settings))
        menu.addItem(.separator())
        entry("Quit Plugin Check", #selector(quit))
    }
    @objc private func openApp() { reveal?(.overview) }
    @objc private func changes() { reveal?(.changes) }
    @objc private func compare() { reveal?(.compare) }
    @objc private func setups() { reveal?(.sets) }
    @objc private func check() { store?.scan("quick") }
    @objc private func refresh() { store?.scan("full") }
    @objc private func settings() {
        reveal?(.overview)
        store?.showWatch = true
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
