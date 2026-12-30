import SwiftUI

struct Song: Equatable { var title, artist, album: String; var length: Double }

/// Apple Music. It announces every change itself; only the cover and the position have to be
/// asked for. Never starts Music.
@MainActor @Observable final class Music {
    static let shared = Music()
    private(set) var song: Song? // nil: stopped or closed
    private(set) var playing = false
    private(set) var cover: NSImage?
    private(set) var tint: Color? // the cover's colour, made bright enough to see on dark
    /// Where the song was, and when. While it plays, the rest is arithmetic.
    private var position = 0.0
    private var positionDate = Date()

    @ObservationIgnored private var coverTask: Task<Void, Never>?
    private nonisolated static let bundle = "com.apple.Music"
    private nonisolated static let coverFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/islet/cover")
    private var running: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundle).isEmpty }

    func start() {
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main) { note in
            let info = note.userInfo ?? [:]
            MainActor.assumeIsolated { Music.shared.changed(info) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if app?.bundleIdentifier == Self.bundle { Music.shared.set(nil, playing: false) } }
        }
        askAll()
    }

    func position(at date: Date) -> Double {
        min(max(position + (playing ? date.timeIntervalSince(positionDate) : 0), 0), song?.length ?? 0)
    }

    func toggle() { tell("playpause") }
    func next() { tell("next track") }
    func back() { tell("back track") } // to the start of the song, or the one before
    func seek(to seconds: Double) {
        position = seconds
        positionDate = .now
        tell("set player position to \(Int(seconds))")
    }
    func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundle) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    /// For the panel, when it opens: someone may have moved the position in Music
    func askPosition() {
        guard running else { return }
        Task {
            guard let text = await Shell.appleScript("tell application \"Music\" to get player position"),
                  let value = Double(text.replacingOccurrences(of: ",", with: ".")) else { return }
            position = value
            positionDate = .now
        }
    }

    private func tell(_ command: String) {
        guard running else { return }
        Task { _ = await Shell.appleScript("tell application \"Music\" to \(command)") }
    }

    private func changed(_ info: [AnyHashable: Any]) {
        let state = info["Player State"] as? String
        guard state == "Playing" || state == "Paused", let title = info["Name"] as? String else { return set(nil, playing: false) }
        set(Song(title: title, artist: info["Artist"] as? String ?? "", album: info["Album"] as? String ?? "",
                 length: (info["Total Time"] as? Double ?? 0) / 1000), playing: state == "Playing")
        askPosition()
    }

    private func set(_ new: Song?, playing now: Bool) {
        if playing != now {
            position = position(at: .now)
            positionDate = .now
            playing = now
        }
        guard new != song else { return }
        if new?.title != song?.title || new?.artist != song?.artist { position = 0; positionDate = .now }
        song = new
        coverTask?.cancel()
        guard new != nil else { cover = nil; tint = nil; return }
        coverTask = Task {
            // Streamed songs can get their cover a moment later: try twice
            for wait in [100, 2000] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled else { return }
                if let image = await Self.fetchCover() {
                    if !Task.isCancelled { cover = image; tint = Self.tint(of: image) }
                    return
                }
            }
            if !Task.isCancelled { cover = nil; tint = nil }
        }
    }

    /// At the start, as Music only announces changes
    private func askAll() {
        guard running else { return }
        Task {
            let text = await Shell.appleScript("""
                set u to character id 31
                tell application "Music"
                    if player state is stopped then return ""
                    set t to current track
                    set l to 0
                    try
                        set l to duration of t
                    end try
                    return (player state as text) & u & (name of t) & u & (artist of t) & u & (album of t) & u & ((l * 1000) as integer)
                end tell
                """)
            guard let fields = text?.components(separatedBy: "\u{1F}"), fields.count == 5, song == nil else { return }
            set(Song(title: fields[1], artist: fields[2], album: fields[3], length: (Double(fields[4]) ?? 0) / 1000), playing: fields[0] == "playing")
            askPosition()
        }
    }

    /// Its most colourful part counts most, so that a red cover on black gives red, not grey
    private static func tint(of image: NSImage) -> Color? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        var sum = (r: 0.0, g: 0.0, b: 0.0, w: 0.0)
        for i in 0 ..< 64 {
            let r = Double(data[i * 4]) / 255, g = Double(data[i * 4 + 1]) / 255, b = Double(data[i * 4 + 2]) / 255
            let weight = 0.05 + (max(r, g, b) - min(r, g, b)) // how colourful
            sum = (sum.r + r * weight, sum.g + g * weight, sum.b + b * weight, sum.w + weight)
        }
        let color = NSColor(srgbRed: sum.r / sum.w, green: sum.g / sum.w, blue: sum.b / sum.w, alpha: 1)
        return Color(nsColor: NSColor(hue: color.hueComponent, saturation: min(color.saturationComponent * 1.2, 0.85),
                                      brightness: max(color.brightnessComponent, 0.85), alpha: 1))
    }

    private nonisolated static func fetchCover() async -> NSImage? {
        try? FileManager.default.removeItem(at: coverFile)
        let written = await Shell.appleScript("""
            on run argv
                tell application "Music"
                    if (count of artworks of current track) is 0 then return "none"
                    set d to raw data of artwork 1 of current track
                end tell
                set f to open for access (POSIX file (item 1 of argv)) with write permission
                try
                    set eof f to 0
                    write d to f
                end try
                close access f
                return "ok"
            end run
            """, [coverFile.path])
        // Only as big as it is shown, twice for Retina: covers can be 3000 px wide
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary
        guard written == "ok", let source = CGImageSourceCreateWithURL(coverFile as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}
