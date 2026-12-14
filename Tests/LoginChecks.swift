import Foundation

@main struct LoginChecks {
    static let manager = FileManager.default

    static func expectProtected(_ item: StartAtLogin) {
        precondition(!item.status.editable)
        for value in [true, false] {
            do {
                try item.setEnabled(value)
                preconditionFailure("Unexpected change to a protected item")
            } catch {}
        }
    }

    static func main() throws {
        // All filesystem access uses a throwaway home. Never register a job or open the app.
        let home = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let library = home.appendingPathComponent("Library")
        try manager.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: home) }
        let folder = library.appendingPathComponent("LaunchAgents")
        let filename = "io.github.plugincheck.mac.start-at-login.plist"
        let path = folder.appendingPathComponent(filename)
        let app = URL(fileURLWithPath: "/Applications/Plugin Check.app")
        let id = "io.github.plugincheck.mac"
        let item = StartAtLogin(home: home, app: app, identifier: id)
        let misplaced = StartAtLogin(
            home: home, app: home.appendingPathComponent("Plugin Check.app"), identifier: id)

        expectProtected(misplaced)
        expectProtected(StartAtLogin(home: home, app: app, identifier: ""))
        precondition(item.status == .off)
        try item.setEnabled(false)
        precondition(!manager.fileExists(atPath: folder.path))

        try item.setEnabled(true)
        precondition(item.status == .on)
        let data = try Data(contentsOf: path)
        let attributes = try manager.attributesOfItem(atPath: path.path)
        precondition(attributes[.posixPermissions] as? Int == 0o600)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
        precondition(plist.count == 7 && plist["Label"] as? String == StartAtLogin.label)
        precondition(plist["AssociatedBundleIdentifiers"] as? [String] == [id])
        precondition(plist["LimitLoadToSessionType"] as? String == "Aqua")
        precondition(plist["RunAtLoad"] as? Bool == true && plist["KeepAlive"] as? Bool == false)
        precondition(plist["ProcessType"] as? String == "Background")
        let args = plist["ProgramArguments"] as! [String]
        precondition(args.count == 6 && args.prefix(3) == ["/bin/zsh", "-f", "-c"])
        precondition(
            args[3].contains("/usr/bin/pgrep")
                && args[3].hasSuffix(#"exec /usr/bin/open -g -j "$1" --args --background"#))
        precondition(args[4] == StartAtLogin.label && args[5] == app.path)
        try item.setEnabled(true)
        let unchanged = try manager.attributesOfItem(atPath: path.path)
        precondition(attributes[.systemFileNumber] as? Int == unchanged[.systemFileNumber] as? Int)
        expectProtected(StartAtLogin(home: home, app: app, identifier: "other.app"))
        let other = folder.appendingPathComponent("unrelated.plist")
        try data.write(to: other)
        try item.setEnabled(false)
        try item.setEnabled(false)
        let files = try manager.contentsOfDirectory(atPath: folder.path)
        precondition(item.status == .off && files == ["unrelated.plist"])

        var modified = plist
        modified["KeepAlive"] = true
        let different = try PropertyListSerialization.data(fromPropertyList: modified, format: .xml, options: 0)
        for bytes in [different, Data(), Data("not a plist".utf8), Data(repeating: 65, count: 17000)] {
            try bytes.write(to: path)
            expectProtected(item)
            let actual = try Data(contentsOf: path)
            precondition(actual == bytes)
        }
        try manager.removeItem(at: path)
        try manager.createSymbolicLink(at: path, withDestinationURL: other)
        expectProtected(item)
        let target = try manager.destinationOfSymbolicLink(atPath: path.path)
        precondition(target == other.path)
        try manager.removeItem(at: path)
        try manager.linkItem(at: other, to: path)
        expectProtected(item)
        try manager.removeItem(at: path)
        try manager.createDirectory(at: path, withIntermediateDirectories: false)
        expectProtected(item)
        try manager.removeItem(at: path)
        let alternate = home.appendingPathComponent("other")
        try manager.moveItem(at: folder, to: alternate)
        try manager.createSymbolicLink(at: folder, withDestinationURL: alternate)
        expectProtected(item)
        let remaining = try manager.contentsOfDirectory(atPath: alternate.path)
        precondition(remaining == ["unrelated.plist"])
        print("Login checks passed. Opt-in, quiet launch arguments, removal, conflicts and links verified.")
    }
}
