import Foundation

enum LayoutKind: String, Codable, CaseIterable { case islands, capsule, full, frame }

/// ~/.config/islet/config.json. Missing keys keep their defaults; edits apply at once.
struct Config: Codable {
    var layout = LayoutKind.islands
    var font = "BlexMono Nerd Font Mono"
    /// Let the layout set OmniWM's outer gaps (the lines marked "-- islet" in its settings)
    var manageGaps = true
    /// More switches for the control center, next to the ones it always has
    var switches: [CustomSwitch] = []

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layout = (try? c.decode(LayoutKind.self, forKey: .layout)) ?? layout
        font = (try? c.decode(String.self, forKey: .font)) ?? font
        manageGaps = (try? c.decode(Bool.self, forKey: .manageGaps)) ?? manageGaps
        switches = (try? c.decode([CustomSwitch].self, forKey: .switches)) ?? switches
    }
}

@MainActor @Observable final class Settings {
    static let shared = Settings()
    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/islet/config.json")
    private(set) var config = Config()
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

    private func load() {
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
    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/omniwm/settings.luau")

    func apply() {
        let file = Self.file.resolvingSymlinksInPath()
        guard let old = try? String(contentsOf: file, encoding: .utf8) else { return }
        var new = old
        for (side, value) in [("top", top), ("bottom", bottom), ("left", left), ("right", right)] {
            new = new.replacingOccurrences(of: "(?m)^(\\s*\(side) = )\\d+(, -- islet)", with: "$1\(value)$2", options: .regularExpression)
        }
        if new != old { try? new.write(to: file, atomically: true, encoding: .utf8) }
    }
}
