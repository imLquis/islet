import SwiftUI

/// Colours from the wallpaper, made by Resources/palette/sync.sh
@MainActor @Observable final class Theme {
    static let shared = Theme()
    private(set) var surface = Color(hex: 0x181616)
    private(set) var raised = Color(hex: 0x756C6C)
    private(set) var dim = Color(hex: 0xA9A2A2)
    private(set) var text = Color(hex: 0xCECACA)
    private(set) var bright = Color(hex: 0xE7E4E4)
    private(set) var border = Color(hex: 0xCECACA, alpha: 0.15)
    private(set) var red = Color(hex: 0xDC93AB)
    private(set) var yellow = Color(hex: 0xC1D274)

    static let file = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".cache/islet/wallpaper_colors.sh")
    @ObservationIgnored private var watchers: [FileWatcher] = []

    func start() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        load()
        let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        watchers = [FileWatcher(Self.file) { [weak self] in self?.load() }]
        // macOS writes the first one when the wallpaper changes, WallpaperMachine the second
        for file in ["com.apple.wallpaper/Store/Index.plist", "WallpaperMachine/status.json"] {
            watchers.append(FileWatcher(support.appendingPathComponent(file)) { [weak self] in self?.sync() })
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
        sync()
    }

    @ObservationIgnored private var pending: Task<Void, Never>?

    /// Makes new colours if the wallpaper or light/dark changed; load() picks them up
    func sync(force: Bool = false) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(500)) // several changes come at once
            guard !Task.isCancelled, let script = Bundle.main.url(forResource: "sync", withExtension: "sh", subdirectory: "palette") else { return }
            let picture = NSScreen.screens.first.flatMap { NSWorkspace.shared.desktopImageURL(for: $0)?.path } ?? ""
            let edge = Settings.shared.config.layout == .frame ? "left" : "top"
            await Shell.run("/bin/bash", [script.path, picture, edge] + (force ? ["force"] : []))
        }
    }

    func layoutChanged() {
        load()
        sync() // measures the part of the wallpaper behind the bar
    }

    private static func toned(_ hex: UInt32, saturation: Double, brightness: Double) -> UInt32 {
        let v = [16, 8, 0].map { Double(hex >> $0 & 255) }, top = v.max()!
        return v.map { UInt32(((top - (top - $0) * saturation) * brightness).rounded()) }.reduce(hex >> 24) { $0 << 8 | $1 }
    }

    private func load() {
        guard let file = try? String(contentsOf: Self.file, encoding: .utf8) else { return }
        var values: [String: UInt32] = [:]
        for line in file.split(separator: "\n") where line.hasPrefix("export ") {
            let pair = line.dropFirst(7).split(separator: "=", maxSplits: 1)
            if pair.count == 2, pair[1].hasPrefix("0x") { values[String(pair[0])] = UInt32(pair[1].dropFirst(2), radix: 16) }
        }
        func set(_ key: String, _ path: ReferenceWritableKeyPath<Theme, Color>) {
            if let v = values[key] { self[keyPath: path] = Color(hex: v & 0xFFFFFF, alpha: Double(v >> 24) / 255) }
        }
        // The others are one big surface: a strong tint that suits small islands is too much there
        if Settings.shared.config.layout != .islands {
            for (key, saturation, brightness) in [("GREY_1", 0.5, 0.75), ("GREY_2", 0.55, 0.8)] {
                values[key] = values[key].map { Self.toned($0, saturation: saturation, brightness: brightness) }
            }
        }
        set("GREY_1", \.surface); set("GREY_2", \.raised); set("GREY_3", \.dim); set("GREY_4", \.text)
        set("WHITE", \.bright); set("BAR_BORDER_COLOR", \.border); set("ACC_RED", \.red); set("ACC_YELLOW", \.yellow)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: alpha)
    }
}

/// Calls back when a file changes. Watches its folder, so it survives files being replaced.
@MainActor final class FileWatcher {
    private var source: DispatchSourceFileSystemObject?
    private var stamp: Date?

    init(_ file: URL, changed: @escaping @MainActor () -> Void) {
        func modified() -> Date? {
            (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        }
        stamp = modified()
        let fd = open(file.deletingLastPathComponent().path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                let now = modified()
                guard let self, now != self.stamp else { return }
                self.stamp = now
                changed()
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
    }
}
