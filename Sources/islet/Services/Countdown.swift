import AppKit

/// One timer, started from the dashboard. It rings, and says so out of the bar, when it is done.
@MainActor @Observable final class Countdown {
    static let shared = Countdown()
    private(set) var end: Date? // while it runs
    private(set) var left: Double? // while it is paused
    var running: Bool { end != nil }
    var active: Bool { end != nil || left != nil }
    @ObservationIgnored private var ringing: Task<Void, Never>?

    func remaining(at date: Date) -> Double { left ?? max(end?.timeIntervalSince(date) ?? 0, 0) }

    func start(minutes: Int) { run(Double(minutes * 60)) }

    func pause() {
        guard let end else { return }
        ringing?.cancel()
        left = max(end.timeIntervalSinceNow, 0)
        self.end = nil
    }

    func resume() { if let left { run(left) } }

    func add(_ seconds: Double) {
        if let end { run(end.timeIntervalSinceNow + seconds) } else if let left { self.left = left + seconds }
    }

    func cancel() {
        ringing?.cancel()
        end = nil
        left = nil
    }

    private func run(_ seconds: Double) {
        ringing?.cancel()
        left = nil
        end = Date().addingTimeInterval(seconds)
        // A continuous clock: also counts while the Mac sleeps, and rings on waking
        ringing = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            end = nil
            NSSound(named: "Glass")?.play()
            Moments.shared.show(.done)
        }
    }

    /// "4:05", "1:02:03"
    static func text(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
