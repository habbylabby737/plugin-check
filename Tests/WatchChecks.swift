import Foundation

@main struct Checks {
    static func main() throws {
        let a = WatchFiles(login: "a", plugins: "p")
        let b = WatchFiles(login: "b", plugins: "p")
        var state = WatchLogic(a, at: 100)
        precondition(!state.shouldCheck(at: 101, busy: false, fullAt: 100))
        state.observe(b, at: 102)
        precondition(!state.shouldCheck(at: 104, busy: false, fullAt: 100))
        precondition(!state.shouldCheck(at: 108, busy: true, fullAt: 100))
        precondition(state.shouldCheck(at: 109, busy: false, fullAt: 100))
        state.finished(success: true, at: 111)
        precondition(!state.shouldCheck(at: 112, busy: false, fullAt: 100))
        state.observe(a, at: 113)
        state.observe(b, at: 116)
        precondition(!state.shouldCheck(at: 117, busy: false, fullAt: 100))
        precondition(state.shouldCheck(at: 120, busy: false, fullAt: 100))
        state.finished(success: false, at: 121)
        precondition(!state.shouldCheck(at: 123, busy: false, fullAt: 100))
        precondition(state.shouldCheck(at: 136, busy: false, fullAt: 100))
        state.finished(success: true, at: 138)
        precondition(state.shouldCheck(at: 1038, busy: false, fullAt: 100))
        state.wake(at: 1070)
        precondition(state.shouldCheck(at: 1075, busy: false, fullAt: 100))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("auth.json")
        let first = WatchFiles.read(in: folder)
        try Data("sample".utf8).write(to: file, options: .atomic)
        let middle = WatchFiles.read(in: folder)
        try Data("sample".utf8).write(to: file, options: .atomic)
        let last = WatchFiles.read(in: folder)
        precondition(first != middle && last != middle)
        try FileManager.default.removeItem(at: folder)
        let s = AlertSummary(
            account: "Account 2",
            events: [.init(id: "a", name: "A", kind: "missing"), .init(id: "b", name: "B", kind: "new")])!
        precondition(s.title == "Account 2 · 2 plugin changes")
        precondition(s.text.contains("No longer installed · A") && s.text.contains("New to this account · B"))
        precondition(AlertSummary(account: "Account 2", events: []) == nil)
        precondition(s.body(hideNames: true) == "Open Plugin Check to review the changes.")
        precondition(s.body(hideNames: false) == s.text)
        print(
            "Switch coalescing, queue, retry, fallback, wake, file replacement, grouped notifications and silence verified."
        )
    }
}
