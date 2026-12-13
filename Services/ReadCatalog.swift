import Foundation

struct ServiceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
enum ReadCatalog {
    static func run(_ mode: String, key: String, ids: [String], testState: String? = nil) throws -> Report {
        guard let tool = Bundle.main.url(forResource: "catalog", withExtension: "py") else {
            throw ServiceError(message: "The inventory helper is missing from the application.")
        }
        let command = Process()
        let output = Pipe()
        let input = Pipe()
        command.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        command.currentDirectoryURL = URL(fileURLWithPath: "/")
        var args = ["-IB", tool.path, mode]
        if let testState, ["start", "full", "quick", "watch"].contains(mode) {
            args += ["--test-state", testState]
        }
        command.arguments = args
        command.standardOutput = output
        command.standardInput = input
        command.standardError = FileHandle.nullDevice
        var payload: [String: Any] = ["key": key]
        if mode == "install" {
            payload["ids"] = ids
            payload["confirm"] = "Install these selected skills"
        }
        let body = try JSONSerialization.data(withJSONObject: payload)
        try command.run()
        if mode == "install" || mode == "seen" || mode == "watch" || mode == "start" {
            try input.fileHandleForWriting.write(contentsOf: body)
        }
        try input.fileHandleForWriting.close()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        command.waitUntilExit()
        if let issue = try? JSONDecoder().decode(Failure.self, from: data) {
            throw ServiceError(message: issue.error)
        }
        guard command.terminationStatus == 0, let result = try? JSONDecoder().decode(Report.self, from: data)
        else {
            throw ServiceError(
                message:
                    "Couldn’t read the plugin list. Check that ChatGPT and Python 3 are available, then try again."
            )
        }
        return result
    }
}
