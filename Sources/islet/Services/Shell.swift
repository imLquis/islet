import Foundation

enum Shell {
    /// Runs a program off the main thread and returns what it printed
    @discardableResult
    static func run(_ path: String, _ arguments: [String], environment: [String: String]? = nil) async -> (output: Data, status: Int32) {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                if let environment { process.environment = environment }
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return done.resume(returning: (Data(), -1)) }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: (data, process.terminationStatus))
            }
        }
    }

    static func appleScript(_ source: String, _ arguments: [String] = []) async -> String? {
        let result = await run("/usr/bin/osascript", ["-e", source] + arguments)
        guard result.status == 0 else { return nil }
        return String(data: result.output, encoding: .utf8)?.trimmingCharacters(in: .newlines)
    }
}
