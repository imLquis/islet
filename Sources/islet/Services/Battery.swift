import Foundation
import IOKit.ps

/// Charge and Low Power Mode. macOS reports changes of both.
@MainActor @Observable final class Battery {
    static let shared = Battery()
    private(set) var percent: Int? // nil: no battery
    private(set) var plugged = false
    private(set) var minutes: Int? // until empty, or full while charging
    private(set) var charging = false
    private(set) var lowPower = false

    func start() {
        let source = IOPSNotificationCreateRunLoopSource({ _ in MainActor.assumeIsolated { Battery.shared.update() } }, nil).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Battery.shared.update() }
        }
        update()
    }

    private func update() {
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(blob).takeRetainedValue() as [CFTypeRef]
        guard let info = sources.lazy.compactMap({ IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any] })
            .first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }) else { percent = nil; return }
        percent = info[kIOPSCurrentCapacityKey] as? Int
        plugged = info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        charging = info[kIOPSIsChargingKey] as? Bool == true
        let left = info[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
        minutes = left > 0 && (charging || !plugged) ? left : nil
    }

    /// For the power source in use. Needs admin rights: macOS asks for the password, unless
    /// a sudoers rule allows these pmset commands (see the dotfiles' README).
    func set(lowPower on: Bool) {
        guard on != lowPower else { return }
        let source = plugged ? "-c" : "-b", value = on ? "1" : "0"
        Task {
            guard await Shell.run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", source, "lowpowermode", value]).status != 0 else { return }
            _ = await Shell.appleScript("do shell script \"/usr/bin/pmset \(source) lowpowermode \(value)\" with prompt \"islet wants to switch Low Power Mode.\" with administrator privileges")
        }
    }
}
