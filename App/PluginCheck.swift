import AppKit
import SwiftUI

@main
@MainActor
enum Entry {
    static var delegate: Delegate?
    static func main() {
        let args = CommandLine.arguments
        let app = NSApplication.shared
        if args.count == 4 && args[1] == "--preview" {
            app.setActivationPolicy(.prohibited)
            do {
                let report: Report
                if args[2] == "demo" {
                    report = ExampleCatalog.make(now: Date(timeIntervalSince1970: 1_797_188_400))
                } else {
                    let data = try Data(contentsOf: URL(fileURLWithPath: args[2]))
                    report = try JSONDecoder().decode(Report.self, from: data)
                }
                try Preview.run(PluginStore(report), folder: args[3])
                exit(0)
            } catch {
                print(error)
                exit(1)
            }
        }
        app.setActivationPolicy(.regular)
        let d = Delegate()
        delegate = d
        app.delegate = d
        app.run()
    }
}
@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    let store = PluginStore(CommandLine.arguments.contains("--demo") ? ExampleCatalog.make() : nil)
    lazy var monitor = AccountWatch()
    let menuAccess = MenuAccess()
    func applicationDidFinishLaunching(_ note: Notification) {
        if let file = Bundle.main.url(forResource: "PluginCheck", withExtension: "icns"),
            let icon = NSImage(contentsOf: file)
        {
            NSApp.applicationIconImage = icon
        }
        let main = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let sub = NSMenu(title: title)
            for item in items { sub.addItem(item) }
            let parent = NSMenuItem()
            parent.submenu = sub
            main.addItem(parent)
        }
        menu(
            "Plugin Check",
            [
                NSMenuItem(
                    title: "About Plugin Check",
                    action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""),
                .separator(),
                NSMenuItem(
                    title: "Hide Plugin Check", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
                NSMenuItem(
                    title: "Quit Plugin Check", action: #selector(NSApplication.terminate(_:)),
                    keyEquivalent: "q"),
            ])
        menu(
            "File",
            [
                NSMenuItem(
                    title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
            ])
        menu(
            "Edit",
            [
                NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
                NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
                NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
                NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
            ])
        func command(_ label: String, _ action: Selector, _ key: String, shift: Bool = false) -> NSMenuItem {
            let entry = NSMenuItem(title: label, action: action, keyEquivalent: key)
            entry.target = self
            entry.keyEquivalentModifierMask = shift ? [.command, .shift] : .command
            return entry
        }
        menu(
            "View",
            [
                command("Find a Plugin", #selector(search), "f"), .separator(),
                command("Overview", #selector(overview), "1"), command("All Plugins", #selector(catalog), "2"),
                command("Compare", #selector(compare), "3"), command("Saved Setups", #selector(saved), "4"),
                command("History", #selector(history), "5"),
            ])
        NSApp.mainMenu = main
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 768),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        win.title = store.demo ? "Plugin Check • Demo" : "Plugin Check"
        win.contentView = NSHostingView(rootView: ContentView(store: store))
        win.setContentSize(NSSize(width: 1100, height: 768))
        win.contentMinSize = NSSize(width: 974, height: 668)
        win.center()
        if !store.demo { win.setFrameAutosaveName("PluginCheckMain") }
        win.isReleasedWhenClosed = false
        self.window = win
        if !store.demo {
            menuAccess.bind(store) { [weak self] section in
                guard let self else { return }
                self.store.choose(section)
                self.window?.makeKeyAndOrderFront(nil)
                NSApp.activate()
            }
            store.monitor = monitor
            monitor.attach(to: store) { [weak self] key in
                self?.store.showAlert(key: key)
                self?.window?.makeKeyAndOrderFront(nil)
                NSApp.activate()
            }
            if !store.watching { store.scan("start") }
        }
        if CommandLine.arguments.contains("--restore-behind") {
            win.orderBack(nil)
        } else if !CommandLine.arguments.contains("--background") {
            win.makeKeyAndOrderFront(nil)
        }
    }
    @objc private func search() { store.focusSearch = UUID() }
    @objc private func overview() { store.choose(.overview) }
    @objc private func catalog() { store.choose(.all) }
    @objc private func compare() { store.choose(.compare) }
    @objc private func saved() { store.choose(.sets) }
    @objc private func history() { store.choose(.history) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        if !store.demo && store.watching { monitor.refreshPermission() }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        store.demo || !store.watching
    }
    func applicationWillTerminate(_ notification: Notification) { if !store.demo { monitor.stop() } }
}
