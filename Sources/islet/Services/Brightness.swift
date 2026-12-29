import AppKit

/// Brightness of the first screen macOS can dim: the built-in one, or an Apple display.
/// macOS has no public way to do this, so the functions are looked up, and missing ones
/// only mean that there is no brightness to show.
@MainActor @Observable final class Brightness {
    static let shared = Brightness()
    private(set) var level: Double? // nil: no such screen is on

    @ObservationIgnored private var display: CGDirectDisplayID = 0
    @ObservationIgnored private var recent: [(date: Date, level: Double)] = []

    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Can = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias Watch = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let get = library.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) }
    private static let set = library.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) }
    private static let can = library.flatMap { dlsym($0, "DisplayServicesCanChangeBrightness") }.map { unsafeBitCast($0, to: Can.self) }
    private static let watch = library.flatMap { dlsym($0, "DisplayServicesRegisterForBrightnessChangeNotifications") }.map { unsafeBitCast($0, to: Watch.self) }

    func start() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Brightness.shared.findDisplay() }
        }
        findDisplay()
    }

    func set(_ new: Double) {
        guard level != nil else { return }
        level = min(max(new, 0), 1)
        recent = []
        _ = Self.set?(display, Float(level!))
    }

    private func findDisplay() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        let found = ids.prefix(Int(count)).first { Self.can?($0) == true } ?? 0
        if found != display, found != 0 {
            _ = Self.watch?(found, found) { _, _, _, _, _ in Task { @MainActor in Brightness.shared.update() } }
        }
        display = found
        recent = []
        level = read()
    }

    private func read() -> Double? {
        var value: Float = 0
        guard display != 0, Self.get?(display, &value) == 0 else { return nil }
        return Double(value)
    }

    private func update() {
        guard let new = read(), let old = level, abs(new - old) > 0.002 else { return }
        level = new
        // A key press is a jump. The light sensor creeps, and should not bring up the display.
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0.date) < 0.4 } + [(now, old)]
        if abs(new - recent[0].level) > 0.04 { HUD.shared.show(.brightness) }
    }
}
