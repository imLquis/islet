import Foundation

struct Workspace: Identifiable, Equatable {
    let id: String // the name, "1"
    var apps: [String]
}

/// OmniWM's workspaces. One long-running `omniwmctl subscribe` says when something changed;
/// only then are the windows asked for.
@MainActor @Observable final class WindowManager {
    static let shared = WindowManager()
    private(set) var workspaces: [Workspace] = []
    private(set) var focused = ""
    /// Called when the workspace or window in front changes: closes an open panel
    @ObservationIgnored var focusChanged: () -> Void = {}

    /// What the bar shows: workspaces with windows, and the focused one
    var shown: [Workspace] { workspaces.filter { !$0.apps.isEmpty || $0.id == focused } }

    @ObservationIgnored private var stream: Process?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var frontWindow: String?

    func start() {
        refresh()
        subscribe()
    }

    func stop() { stream?.terminationHandler = nil; stream?.terminate() }

    func go(to id: String) {
        focused = id // at once; OmniWM confirms it a moment later
        Task { _ = await Self.run(["command", "switch-workspace", id]) }
    }

    private func subscribe() {
        let process = Self.process(["subscribe", "focus,active-workspace,windows-changed", "--reconnect", "--format", "ndjson"])
        let pipe = Pipe()
        process.standardOutput = pipe
        let lines = LineReader()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            let events = lines.add(data).compactMap { try? JSONDecoder().decode(Event.self, from: $0) }
            Task { @MainActor in events.forEach(WindowManager.shared.handle) }
        }
        // OmniWM may be restarted: try again, not too eagerly
        process.terminationHandler = { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                WindowManager.shared.start()
            }
        }
        do { try process.run(); stream = process } catch {
            Task { try? await Task.sleep(for: .seconds(30)); subscribe() }
        }
    }

    private func handle(_ event: Event) {
        switch event.channel {
        case "active-workspace":
            if let name = event.result?.payload?.workspace?.rawName, name != focused { focused = name; focusChanged() }
        case "focus":
            let window = event.result?.payload?.window?.id
            if window != frontWindow { frontWindow = window; focusChanged() }
        default: break
        }
        refresh()
    }

    /// Several events come at once, so wait a moment and ask only once
    private func refresh() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            async let spacesReply = Self.run(["query", "workspaces", "--format", "json"])
            async let windowsReply = Self.run(["query", "windows", "--format", "json"])
            guard let spaces = Self.decode(await spacesReply)?.workspaces,
                  let windows = Self.decode(await windowsReply)?.windows, !Task.isCancelled else { return }
            let new = spaces.map { space in
                var apps: [String] = []
                for window in windows where window.workspace?.rawName == space.rawName && window.isScratchpad != true {
                    if let name = window.app?.name, !apps.contains(name) { apps.append(name) }
                }
                return Workspace(id: space.rawName, apps: apps)
            }
            if new != workspaces { workspaces = new }
            if let current = spaces.first(where: { $0.isFocused == true })?.rawName, current != focused { focused = current }
        }
    }

    // MARK: omniwmctl

    private struct Event: Decodable { var channel: String?; var result: Result? }
    private struct Result: Decodable { var payload: Payload? }
    private struct Payload: Decodable { var workspace: Space?; var window: Window?; var workspaces: [Space]?; var windows: [Window]? }
    private struct Space: Decodable { var rawName: String; var isFocused: Bool? }
    private struct App: Decodable { var name: String? }
    private struct Window: Decodable { var id: String?; var app: App?; var workspace: Space?; var isScratchpad: Bool? }

    private nonisolated static func decode(_ data: Data) -> Payload? {
        (try? JSONDecoder().decode(Event.self, from: data))?.result?.payload
    }

    private nonisolated static func process(_ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ["/opt/homebrew/bin/omniwmctl", "/usr/local/bin/omniwmctl"]
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/opt/homebrew/bin/omniwmctl")
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        return process
    }

    private nonisolated static func run(_ arguments: [String]) async -> Data {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = process(arguments), pipe = Pipe()
                process.standardOutput = pipe
                guard (try? process.run()) != nil else { return done.resume(returning: Data()) }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: data)
            }
        }
    }
}

/// Cuts a stream into lines. Only used from one pipe's handler, so never by two threads.
private final class LineReader: @unchecked Sendable {
    private var buffer = Data()
    func add(_ data: Data) -> [Data] {
        buffer.append(data)
        var lines = buffer.split(separator: 10, omittingEmptySubsequences: false).map { Data($0) }
        buffer = lines.removeLast()
        return lines
    }
}
