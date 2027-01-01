import AppKit

struct Workspace: Identifiable, Equatable {
    let id: String // the name, "1"
    var apps: [String]
}

struct AppWindow: Identifiable, Equatable {
    let id, app, title, workspace: String
    let focused, visible: Bool
    let slot: Int? // a pop-up's scratchpad
    var number: Int? // macOS's own id for it, for its picture
    var column: Int? // where it is tiled, from the left; nil: it floats
    var size = CGSize.zero
}

/// An app that OmniWM shows as a pop-up: a popup({...}) line in its init.luau
struct PopupApp: Identifiable, Equatable {
    let id: Int // the scratchpad slot
    let bundle, name: String
}

/// OmniWM's workspaces and windows. One long-running `omniwmctl subscribe` says when something changed;
/// only then are the windows asked for.
@MainActor @Observable final class WindowManager {
    static let shared = WindowManager()
    private(set) var workspaces: [Workspace] = []
    private(set) var focused = ""
    private(set) var windows: [AppWindow] = []
    private(set) var popups: [PopupApp] = []
    private(set) var frontApp = ""
    /// Called when the workspace or window in front changes: closes an open panel
    @ObservationIgnored var focusChanged: () -> Void = {}
    /// Called with the windows that were just in front, when another workspace or window comes
    @ObservationIgnored var leaving: ([AppWindow]) -> Void = { _ in }
    /// Called when the windows have been asked for again
    @ObservationIgnored var updated: () -> Void = {}

    /// What the bar shows: workspaces with windows, and the focused one
    var shown: [Workspace] { workspaces.filter { !$0.apps.isEmpty || $0.id == focused } }

    @ObservationIgnored private var stream: Process?
    @ObservationIgnored private var waiting = false
    @ObservationIgnored private var refreshed = Date.distantPast
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var frontWindow: String?

    func start() {
        loadPopups()
        frontApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if app?.activationPolicy == .regular, let name = app?.localizedName { WindowManager.shared.frontApp = name } }
        }
        connect()
    }

    private func connect() {
        refresh()
        subscribe()
    }

    private func loadPopups() {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/omniwm/init.luau")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        let new: [PopupApp] = text.split(separator: "\n").compactMap { line in
            guard line.hasPrefix("popup("), let match = line.firstMatch(of: /bundleId = "([^"]+)", *slot = (\d+)/), let slot = Int(match.2) else { return nil }
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: String(match.1))
            return PopupApp(id: slot, bundle: String(match.1), name: url?.deletingPathExtension().lastPathComponent ?? String(match.1))
        }
        if new != popups { popups = new }
    }

    func stop() { stream?.terminationHandler = nil; stream?.terminate() }

    func go(to id: String) {
        focused = id // at once; OmniWM confirms it a moment later
        Task { await Self.run(["command", "switch-workspace", id]) }
    }

    func go(to window: AppWindow) { Task { await Self.run(["window", "navigate", window.id]) } }
    func close(_ window: AppWindow) { Task { await Self.run(["window", "close", window.id]); refresh() } }
    /// OmniWM's overview of all workspaces
    func overview() { Task { await Self.run(["command", "toggle-overview"]) } }
    func move(_ id: String, to workspace: String) { Task { await Self.run(["window", "move-to-workspace", id, workspace]); refresh() } }

    func toggle(_ popup: PopupApp) {
        if windows.contains(where: { $0.slot == popup.id }) {
            Task { await Self.run(["command", "scratchpad", "toggle", String(popup.id)]) }
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: popup.bundle) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    private func subscribe() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.tool)
        process.arguments = ["subscribe", "focus,active-workspace,windows-changed", "--reconnect", "--format", "ndjson"]
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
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
                WindowManager.shared.connect()
            }
        }
        do { try process.run(); stream = process } catch {
            Task { try? await Task.sleep(for: .seconds(30)); subscribe() }
        }
    }

    private func handle(_ event: Event) {
        var urgent = false
        switch event.channel {
        case "active-workspace":
            if let name = event.result?.payload?.workspace?.rawName, name != focused {
                let old = focused
                leaving(windows.filter { $0.workspace == old && $0.slot == nil })
                focused = name; focusChanged(); urgent = true
            }
        case "focus":
            let window = event.result?.payload?.window?.id
            if window != frontWindow {
                leaving(windows.filter { $0.id == frontWindow && $0.workspace == focused })
                frontWindow = window; focusChanged(); urgent = true
            }
        default: break
        }
        refresh(urgent: urgent)
    }

    /// Several events come at once, so wait a moment and ask only once. Titles can change many
    /// times a second (a terminal's spinner), so without a new focus it is once a second at most.
    private func refresh(urgent: Bool = true) {
        if !urgent, waiting { return }
        pending?.cancel()
        waiting = true
        let wait = urgent ? 0.04 : max(0.04, 1 - Date().timeIntervalSince(refreshed))
        pending = Task {
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            waiting = false
            refreshed = Date()
            async let spacesReply = Self.run(["query", "workspaces", "--format", "json"])
            async let windowsReply = Self.run(["query", "windows", "--format", "json"])
            guard let spaces = Self.decode(await spacesReply)?.workspaces,
                  let windows = Self.decode(await windowsReply)?.windows, !Task.isCancelled else { return }
            // By number, 1 2 3 …, not grouped by monitor as OmniWM lists them; "10" after "9"
            let new = spaces.sorted { $0.rawName.localizedStandardCompare($1.rawName) == .orderedAscending }.map { space in
                var apps: [String] = []
                for window in windows where window.workspace?.rawName == space.rawName && window.isScratchpad != true {
                    if let name = window.app?.name, !apps.contains(name) { apps.append(name) }
                }
                return Workspace(id: space.rawName, apps: apps)
            }
            let list = windows.compactMap { window in
                window.id.map {
                    AppWindow(id: $0, app: window.app?.name ?? "", title: window.title ?? "", workspace: window.workspace?.rawName ?? "",
                              focused: window.isFocused == true, visible: window.isVisible == true, slot: window.scratchpadIndex,
                              number: window.windowId, column: window.mode == "tiling" ? window.columnIndex : nil,
                              size: CGSize(width: window.frame?.width ?? 0, height: window.frame?.height ?? 0))
                }
            }
            if list != self.windows { self.windows = list }
            if new != workspaces { workspaces = new }
            loadPopups() // again each time, so a changed init.luau shows without restarting islet
            if let current = spaces.first(where: { $0.isFocused == true })?.rawName, current != focused { focused = current }
            updated()
        }
    }

    // MARK: omniwmctl

    private struct Event: Decodable { var channel: String?; var result: Result? }
    private struct Result: Decodable { var payload: Payload? }
    private struct Payload: Decodable { var workspace: Space?; var window: Window?; var workspaces: [Space]?; var windows: [Window]? }
    private struct Space: Decodable { var rawName: String; var isFocused: Bool? }
    private struct App: Decodable { var name: String? }
    private struct Frame: Decodable { var width, height: Double }
    private struct Window: Decodable { var id: String?; var app: App?; var workspace: Space?; var title: String?
        var isScratchpad, isFocused, isVisible: Bool?; var scratchpadIndex: Int?
        var windowId, columnIndex: Int?; var mode: String?; var frame: Frame? }

    private nonisolated static func decode(_ data: Data) -> Payload? {
        (try? JSONDecoder().decode(Event.self, from: data))?.result?.payload
    }

    private nonisolated static let tool = ["/opt/homebrew/bin/omniwmctl", "/usr/local/bin/omniwmctl"]
        .first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/opt/homebrew/bin/omniwmctl"

    @discardableResult
    private nonisolated static func run(_ arguments: [String]) async -> Data { await Shell.run(tool, arguments).output }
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
