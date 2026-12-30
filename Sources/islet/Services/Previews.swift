import ScreenCaptureKit
import SwiftUI

/// Small pictures of windows, for the workspace and app panels. Each costs macOS a few
/// milliseconds (measured: 15 to 40 ms, about 7 ms of WindowServer's time), and they are taken
/// before they are needed: of a workspace's windows when you leave
/// it (they are still drawn then), and of a window when another one comes to the front. Opening a
/// panel only takes those still missing. Two at a time at most; never on a timer. In memory only,
/// 30 MB at most: the ones looked at longest ago go first. Needs Screen Recording; without it the
/// panels show app icons.
@MainActor @Observable final class Previews {
    static let shared = Previews()
    static let width: CGFloat = 240 // in points, as shown
    private static let limit = 30 << 20 // bytes

    private(set) var shots: [Int: CGImage] = [:] // by window number
    private(set) var allowed = CGPreflightScreenCaptureAccess()
    @ObservationIgnored private var used: [Int: Date] = [:]
    @ObservationIgnored private var taken: [Int: Date] = [:]
    @ObservationIgnored private var queue: [AppWindow] = []
    @ObservationIgnored private var running = 0
    @ObservationIgnored private var known: [Int: SCWindow] = [:]
    @ObservationIgnored private var listed = Date.distantPast

    func start() {
        WindowManager.shared.leaving = { Previews.shared.take($0) }
    }

    /// Asks macOS for the permission, once; after that only System Settings can give it
    func allow() {
        if !CGRequestScreenCaptureAccess() {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture")!)
        }
    }

    /// When a panel opens: what it shows was looked at now, and the missing ones are taken
    func show(_ windows: [AppWindow]) {
        allowed = CGPreflightScreenCaptureAccess()
        let now = Date()
        for case let number? in windows.map(\.number) { used[number] = now }
        take(windows.filter { $0.number.map { shots[$0] == nil } ?? false })
        // Windows that are gone
        let alive = Set(WindowManager.shared.windows.compactMap(\.number))
        for number in shots.keys where !alive.contains(number) { shots[number] = nil; used[number] = nil; taken[number] = nil }
    }

    func take(_ windows: [AppWindow]) {
        guard allowed else { return }
        let now = Date()
        for window in windows {
            guard let number = window.number, window.size.width > 0, now.timeIntervalSince(taken[number] ?? .distantPast) > 1,
                  !queue.contains(where: { $0.number == number }) else { continue }
            taken[number] = now
            queue.append(window)
        }
        next()
    }

    private func next() {
        while running < 2, !queue.isEmpty {
            let window = queue.removeFirst()
            running += 1
            Task {
                let image = await capture(window)
                running -= 1
                if let image, let number = window.number { store(image, for: number) }
                next()
            }
        }
    }

    private func store(_ image: CGImage, for number: Int) {
        shots[number] = image
        used[number] = used[number] ?? Date()
        var total = shots.values.reduce(0) { $0 + $1.bytesPerRow * $1.height }
        for (old, _) in used.sorted(by: { $0.value < $1.value }) where total > Self.limit && old != number {
            if let shot = shots.removeValue(forKey: old) { total -= shot.bytesPerRow * shot.height }
            used[old] = nil
        }
    }

    /// A failed picture leaves the one before in place
    private func capture(_ window: AppWindow) async -> CGImage? {
        guard let number = window.number, let found = await find(number) else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: found)
        let scale = NSScreen.main?.backingScaleFactor ?? 2, frame = found.frame
        guard frame.width > 0, frame.height > 0 else { return nil }
        let width = Int(Self.width * scale), height = Int((Self.width * scale * frame.height / frame.width).rounded())
        let picture: CGImage? = await Self.within(seconds: 5) {
            if #available(macOS 26, *) {
                let config = SCScreenshotConfiguration()
                config.width = width
                config.height = height
                config.showsCursor = false
                config.ignoreShadows = true
                return try? await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config).sdrImage
            } else {
                let config = SCStreamConfiguration()
                config.width = width
                config.height = height
                config.showsCursor = false
                config.ignoreShadowsSingleWindow = true
                return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            }
        }
        return picture.flatMap(Self.copy)
    }

    /// ScreenCaptureKit's list of windows is itself slow to get: kept, and asked for again only
    /// for a window it does not know yet
    private func find(_ number: Int) async -> SCWindow? {
        if let window = known[number] { return window }
        guard Date().timeIntervalSince(listed) > 2 else { return nil }
        listed = Date()
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return nil }
        known = Dictionary(content.windows.map { (Int($0.windowID), $0) }, uniquingKeysWith: { a, _ in a })
        return known[number]
    }

    /// Into islet's own memory, so that macOS does not keep it for us. Nil if it came out blank,
    /// as happens in the middle of a switch.
    private nonisolated static func copy(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let row = context.bytesPerRow, h = image.height, w = image.width
        let blank = stride(from: 0, to: h, by: max(h / 8, 1)).allSatisfy { y in
            stride(from: 0, to: w, by: max(w / 8, 1)).allSatisfy { x in data[y * row + x * 4] == 0 }
        }
        return blank ? nil : context.makeImage()
    }

    private nonisolated static func within<T: Sendable>(seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await work() }
            group.addTask { try? await Task.sleep(for: .seconds(seconds)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
