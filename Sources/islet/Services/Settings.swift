import AppKit

enum LayoutKind: String, Codable, CaseIterable { case islands, capsule, full, frame }

/// The edge of the screen that the bar is on
enum Side: String, Codable, CaseIterable {
    case left, top, bottom, right
    var vertical: Bool { self == .left || self == .right }
    enum Corner { case start, end } // of an edge: the top or left one, and the other
}

/// ~/.config/islet/config.json. Missing keys keep their defaults; edits apply at once.
struct Config: Codable {
    var layout = LayoutKind.islands
    /// Where the bar is on monitors that have no side of their own
    var position = Side.left
    var font = "BlexMono Nerd Font Mono"
    /// Let the layout set OmniWM's outer gaps (the lines marked "-- islet" in its settings)
    var manageGaps = true
    /// Moments (volume, notifications, the timer ringing) out of the middle of the bar, in place
    /// of the small volume and brightness display
    var island = true
    /// Keep the menu bar, set to hide in System Settings, from sliding in when the pointer
    /// reaches the top of the screen
    var keepMenuBarHidden = false
    /// More switches for the control center, next to the ones it always has
    var switches: [CustomSwitch] = []

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layout = (try? c.decode(LayoutKind.self, forKey: .layout)) ?? layout
        position = (try? c.decode(Side.self, forKey: .position)) ?? position
        font = (try? c.decode(String.self, forKey: .font)) ?? font
        manageGaps = (try? c.decode(Bool.self, forKey: .manageGaps)) ?? manageGaps
        island = (try? c.decode(Bool.self, forKey: .island)) ?? island
        keepMenuBarHidden = (try? c.decode(Bool.self, forKey: .keepMenuBarHidden)) ?? keepMenuBarHidden
        switches = (try? c.decode([CustomSwitch].self, forKey: .switches)) ?? switches
    }
}

@MainActor @Observable final class Settings {
    static let shared = Settings()
    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/islet/config.json")
    private(set) var config = Config()
    /// Monitors with a side of their own, by display UUID. Kept out of config.json, which
    /// people share with their dotfiles.
    struct Monitor: Codable { var name: String; var side: Side }
    private(set) var monitors = UserDefaults.standard.data(forKey: "monitors")
        .flatMap { try? JSONDecoder().decode([String: Monitor].self, from: $0) } ?? [:]
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private var watcher: FileWatcher?

    func start() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: Self.file.path) { load() } else { save() }
        watcher = FileWatcher(Self.file) { [weak self] in self?.load(); self?.changed() }
    }

    func set(layout: LayoutKind) {
        guard layout != config.layout else { return }
        config.layout = layout
        save()
        changed()
    }

    func side(of screen: NSScreen) -> Side { monitors[screen.uuid]?.side ?? config.position }

    /// Without a screen: for all monitors
    func set(side: Side, on screen: NSScreen?) {
        if let screen {
            monitors[screen.uuid] = Monitor(name: screen.localizedName, side: side)
        } else {
            monitors = [:]
            config.position = side
            save()
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(monitors), forKey: "monitors")
        changed()
    }

    func load() {
        // A file that doesn't parse (half-finished edit) leaves everything as it was
        if let data = try? Data(contentsOf: Self.file), let new = try? JSONDecoder().decode(Config.self, from: data) { config = new }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? encoder.encode(config).write(to: Self.file)
    }
}

/// Outer window gaps, written into OmniWM's settings, which it reloads by itself.
struct Gaps: Equatable {
    var top, bottom, left, right: Int
    /// A monitor whose gaps differ from the ones for all
    struct Override { let uuid, name: String; let gaps: Gaps }
    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/omniwm/settings.luau")

    func apply(overrides: [Override] = []) {
        let file = Self.file.resolvingSymlinksInPath()
        guard let old = try? String(contentsOf: file, encoding: .utf8) else { return }
        var new = old
        for (side, value) in [("top", top), ("bottom", bottom), ("left", left), ("right", right)] {
            new = new.replacingOccurrences(of: "(?m)^(\\s*\(side) = )\\d+(, -- islet)", with: "$1\(value)$2", options: .regularExpression)
        }
        // The line "monitorGapOverrides = {}, -- islet"
        let entries = overrides.map { o in
            let name = o.name.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            return "{ id = \"\(o.uuid)\", monitorDisplayUUID = \"\(o.uuid)\", monitorName = \"\(name)\", outerGapTop = \(o.gaps.top), outerGapBottom = \(o.gaps.bottom), outerGapLeft = \(o.gaps.left), outerGapRight = \(o.gaps.right) }"
        }
        let list = entries.isEmpty ? "{}" : "{ \(entries.joined(separator: ", ")) }"
        if let line = new.range(of: "(?s)(?<=\\bmonitorGapOverrides = )\\{.*?\\}(?=, -- islet)", options: .regularExpression) {
            new.replaceSubrange(line, with: list)
        }
        if new != old { try? new.write(to: file, atomically: true, encoding: .utf8) }
    }
}

extension NSScreen {
    /// Stays the same when the monitor is plugged in again, unlike its number
    var uuid: String {
        let id = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
