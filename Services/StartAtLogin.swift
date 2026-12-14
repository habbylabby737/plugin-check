import Darwin
import Foundation

/// A one-shot user login job. Opening settings never creates a file or starts a process.
struct StartAtLogin {
    enum Status: Equatable {
        case off, on, misplaced, conflict, inaccessible
        var editable: Bool { self == .off || self == .on }
    }

    static let label = "io.github.plugincheck.mac.start-at-login"
    static let installedPath = "/Applications/Plugin Check.app"
    static var current: Self {
        Self(
            home: FileManager.default.homeDirectoryForCurrentUser,
            app: Bundle.main.bundleURL, identifier: Bundle.main.bundleIdentifier ?? "")
    }

    let home: URL
    let app: URL
    let identifier: String
    private var filename: String { Self.label + ".plist" }
    private enum Failure: Error { case unavailable, changed }

    // Do not reopen a window if macOS already restored the app. The path is passed as
    // an argument, and no user-provided values are interpolated into the command.
    private var job: [String: Any] {
        let launch = #"""
            if /usr/bin/pgrep -U "$UID" -f '^/Applications/Plugin Check[.]app/Contents/MacOS/PluginCheck([[:space:]]|$)' >/dev/null; then
                exit 0
            fi
            exec /usr/bin/open -g -j "$1" --args --background
            """#
        return [
            "Label": Self.label,
            "AssociatedBundleIdentifiers": [identifier],
            "LimitLoadToSessionType": "Aqua",
            "ProgramArguments": ["/bin/zsh", "-f", "-c", launch, Self.label, Self.installedPath],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Background",
        ]
    }

    var status: Status {
        guard app.path == Self.installedPath, !identifier.isEmpty else { return .misplaced }
        do {
            guard let dir = try openDirectory(create: false) else { return .off }
            defer { close(dir) }
            return try inspect(dir)
        } catch {
            return .inaccessible
        }
    }

    /// Only change our own exact job. Settings take effect at the next graphical login.
    func setEnabled(_ enabled: Bool) throws {
        guard app.path == Self.installedPath, !identifier.isEmpty else { throw Failure.unavailable }
        guard let dir = try openDirectory(create: enabled) else { return }
        defer { close(dir) }
        let before = try inspect(dir)
        guard before.editable else { throw Failure.changed }
        if enabled && before == .off {
            try install(in: dir)
        } else if !enabled && before == .on {
            guard unlinkat(dir, filename, 0) == 0 else { throw Failure.unavailable }
        }
        guard try inspect(dir) == (enabled ? .on : .off) else { throw Failure.changed }
    }

    // Keep all file operations relative to the same verified directory descriptor.
    private func openDirectory(create: Bool) throws -> Int32? {
        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        let library = open(home.appendingPathComponent("Library").path, flags)
        guard library >= 0 else { throw Failure.unavailable }
        defer { close(library) }
        var info = stat()
        guard fstat(library, &info) == 0, info.st_uid == getuid() else { throw Failure.unavailable }
        if create && mkdirat(library, "LaunchAgents", 0o700) != 0 && errno != EEXIST {
            throw Failure.unavailable
        }
        let dir = openat(library, "LaunchAgents", flags)
        if dir < 0 && errno == ENOENT && !create { return nil }
        guard dir >= 0 else { throw Failure.unavailable }
        guard fstat(dir, &info) == 0, info.st_uid == getuid(), info.st_mode & 0o022 == 0 else {
            close(dir)
            throw Failure.unavailable
        }
        return dir
    }

    private func inspect(_ dir: Int32) throws -> Status {
        let fd = openat(dir, filename, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        if fd < 0 {
            if errno == ENOENT { return .off }
            if errno == ELOOP { return .conflict }
            throw Failure.unavailable
        }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
            info.st_nlink == 1, info.st_mode & 0o022 == 0, info.st_size > 0, info.st_size <= 16384
        else { return .conflict }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        guard let data = try file.read(upToCount: 16385), data.count == info.st_size,
            let found = try? PropertyListSerialization.propertyList(from: data, format: nil) as? NSDictionary,
            found.isEqual(NSDictionary(dictionary: job))
        else { return .conflict }
        return .on
    }

    private func install(in dir: Int32) throws {
        let data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
        let temporary = ".plugin-check-\(UUID().uuidString).tmp"
        let fd = openat(dir, temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure.unavailable }
        defer {
            close(fd)
            unlinkat(dir, temporary, 0)
        }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        try file.write(contentsOf: data)
        try file.synchronize()
        // Publish only a complete file, without replacing one that appeared during the write.
        guard renameatx_np(dir, temporary, dir, filename, UInt32(RENAME_EXCL)) == 0 else {
            throw Failure.changed
        }
    }
}
