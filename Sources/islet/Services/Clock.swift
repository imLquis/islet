import SwiftUI

/// Ticks when the minute changes, and never in between.
@MainActor @Observable final class Clock {
    static let shared = Clock()
    private(set) var now = Date()
    @ObservationIgnored private var timer: Timer?

    func start() {
        tick()
        for name in [NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Clock.shared.tick() }
            }
        }
        NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Clock.shared.tick() }
        }
    }

    private func tick() {
        now = Date()
        timer?.invalidate()
        let next = Calendar.current.nextDate(after: now, matching: DateComponents(second: 0), matchingPolicy: .nextTime)!
        let timer = Timer(fire: next, interval: 0, repeats: false) { _ in MainActor.assumeIsolated { Clock.shared.tick() } }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
