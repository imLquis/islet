import SwiftUI

/// Colours from the wallpaper. The file is written by the dotfiles' wallsync.sh; until this
/// project makes its own palette, that script (run by SketchyBar) has to do it.
@MainActor @Observable final class Theme {
    static let shared = Theme()
    private(set) var surface = Color(hex: 0x181616)
    private(set) var raised = Color(hex: 0x756C6C)
    private(set) var dim = Color(hex: 0xA9A2A2)
    private(set) var text = Color(hex: 0xCECACA)
    private(set) var bright = Color(hex: 0xE7E4E4)
    private(set) var border = Color(hex: 0xCECACA, alpha: 0.15)
    private(set) var red = Color(hex: 0xDC93AB)

    static let file = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".cache/sketchybar/wallpaper_colors.sh")
    private var watcher: FileWatcher?

    func start() {
        load()
        watcher = FileWatcher(Self.file) { [weak self] in self?.load() }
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
        set("GREY_1", \.surface); set("GREY_2", \.raised); set("GREY_3", \.dim); set("GREY_4", \.text)
        set("WHITE", \.bright); set("BAR_BORDER_COLOR", \.border); set("ACC_RED", \.red)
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
