import SwiftUI

/// ~/.config/islet/colors.json: "#rrggbb" or "#rrggbbaa" for each of these names. Edits apply
/// at once. Without the file, or for names it leaves out, these are the colours.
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

    static let file = Settings.file.deletingLastPathComponent().appendingPathComponent("colors.json")
    @ObservationIgnored private var watcher: FileWatcher?

    func start() {
        load()
        watcher = FileWatcher(Self.file) { [weak self] in self?.load() }
    }

    private static func toned(_ hex: UInt32, saturation: Double, brightness: Double) -> UInt32 {
        let v = [16, 8, 0].map { Double(hex >> $0 & 255) }, top = v.max()!
        return v.map { UInt32(((top - (top - $0) * saturation) * brightness).rounded()) }.reduce(hex >> 24) { $0 << 8 | $1 }
    }

    /// Also when the layout changes: it decides how strong the tint is
    func load() {
        guard let data = try? Data(contentsOf: Self.file),
              let file = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        var values = file.compactMapValues { text -> UInt32? in
            guard text.hasPrefix("#"), let hex = UInt32(text.dropFirst(), radix: 16) else { return nil }
            switch text.count {
            case 7: return 0xFF00_0000 | hex
            case 9: return hex << 24 | hex >> 8 // rrggbbaa to aarrggbb
            default: return nil
            }
        }
        // The others are one big surface: a strong tint that suits small islands is too much there
        if Settings.shared.config.layout != .islands {
            for (key, saturation, brightness) in [("surface", 0.5, 0.75), ("raised", 0.55, 0.8)] {
                values[key] = values[key].map { Self.toned($0, saturation: saturation, brightness: brightness) }
            }
        }
        for (key, path) in Self.colors {
            if let v = values[key] { self[keyPath: path] = Color(hex: v & 0xFFFFFF, alpha: Double(v >> 24) / 255) }
        }
    }

    private static let colors: [String: ReferenceWritableKeyPath<Theme, Color>] = [
        "surface": \.surface, "raised": \.raised, "dim": \.dim, "text": \.text, "bright": \.bright,
        "border": \.border, "red": \.red, "yellow": \.yellow,
    ]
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
