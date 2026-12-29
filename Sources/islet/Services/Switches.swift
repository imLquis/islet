import AppKit
import IOKit.pwr_mgt

/// A switch of your own for the control center, from config.json. It is on while a process
/// with that name runs; the command, run by sh, turns it over.
struct CustomSwitch: Codable, Equatable, Identifiable {
    var name, symbol, process, command: String
    var id: String { name }
}

@MainActor @Observable final class Switches {
    static let shared = Switches()
    private(set) var on: Set<String> = [] // names of the custom ones
    private(set) var dark = true
    private(set) var awake = false
    @ObservationIgnored private var assertion: IOPMAssertionID = 0

    func start() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Switches.shared.readDark() }
        }
        readDark()
    }

    /// Looks which processes run. The control center asks when it opens.
    func refresh() async {
        var found: Set<String> = []
        for item in Settings.shared.config.switches where await Shell.run("/usr/bin/pgrep", ["-x", item.process]).status == 0 { found.insert(item.name) }
        if found != on { on = found }
    }

    func flip(_ item: CustomSwitch) {
        on.formSymmetricDifference([item.name]) // at once; refresh() corrects it if it failed
        Task {
            await Shell.run("/bin/sh", ["-c", item.command])
            await refresh()
        }
    }

    /// No sleep by itself, of screen or Mac, until switched off or islet quits
    func toggleAwake() {
        if awake {
            IOPMAssertionRelease(assertion)
            awake = false
        } else {
            awake = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                "islet: keep awake" as CFString, &assertion) == kIOReturnSuccess
        }
    }

    func toggleDark() { Self.setDark?(!dark) }

    private func readDark() { dark = CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication) as? String == "Dark" }

    /// The public way needs access to System Events; this is what System Settings' switch does
    private typealias SetDark = @convention(c) (Bool) -> Void
    private static let setDark = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        .flatMap { dlsym($0, "SLSSetAppearanceThemeLegacy") }.map { unsafeBitCast($0, to: SetDark.self) }
}
