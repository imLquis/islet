import AppKit

enum PowerAction: String, CaseIterable, Identifiable {
    case lock = "Lock", sleep = "Sleep", logOut = "Log out", restart = "Restart", shutDown = "Shut down"
    var id: Self { self }

    var symbol: String {
        switch self {
        case .lock: "lock.fill"
        case .sleep: "moon.fill"
        case .logOut: "rectangle.portrait.and.arrow.right"
        case .restart: "arrow.clockwise"
        case .shutDown: "power"
        }
    }

    /// Log out, restart and shut down bring up macOS's own question first
    func run() {
        switch self {
        case .lock:
            typealias Lock = @convention(c) () -> Int32
            if let library = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY), let lock = dlsym(library, "SACLockScreenImmediate") {
                _ = unsafeBitCast(lock, to: Lock.self)()
            } else {
                Task { await Shell.run("/usr/bin/pmset", ["displaysleepnow"]) } // locks too, if set to ask for the password
            }
        case .sleep: Task { await Shell.run("/usr/bin/pmset", ["sleepnow"]) }
        case .logOut: Self.ask("logo")
        case .restart: Self.ask("rrst")
        case .shutDown: Self.ask("rsdn")
        }
    }

    /// The events that the Apple menu sends for its entries that end in "…"
    private static func ask(_ event: String) {
        let code = event.utf8.reduce(0) { $0 << 8 | AEEventID($1) }
        Task.detached { // the first time, macOS asks for permission, which blocks
            let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: code,
                                               targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.loginwindow"),
                                               returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
            _ = try? event.sendEvent(options: .noReply, timeout: 60)
        }
    }
}
