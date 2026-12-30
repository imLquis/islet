import ServiceManagement
import SwiftUI

// islet                     run the shell
// islet layout [name|next]  switch the layout, or print it
// islet position [left|top|bottom|right [all]]  move the bar on the monitor with
//                           the mouse, or on all; or print where it is
// islet toggle <panel>      open or close a panel on the main screen
// islet island              open or close the island on the screen in front
// islet timer <minutes|stop> start the island's timer, or stop it
// islet snapshot <file>     draw the shell's windows into a PNG (needs no permission)
// islet login [on|off]      start at login, or say whether it does
// islet quit
MainActor.assumeIsolated {
    let arguments = Array(CommandLine.arguments.dropFirst())

    if let command = arguments.first {
        let sides = Side.allCases.map(\.rawValue)
        let layouts = LayoutKind.allCases.map(\.rawValue)
        switch (command, arguments.count) {
        case ("layout", 1):
            let data = try? Data(contentsOf: Settings.file)
            print((data.flatMap { try? JSONDecoder().decode(Config.self, from: $0) } ?? Config()).layout.rawValue)
            exit(0)
        case ("layout", 2) where layouts.contains(arguments[1]) || arguments[1] == "next",
             ("position", 2) where sides.contains(arguments[1]),
             ("position", 3) where sides.contains(arguments[1]) && arguments[2] == "all",
             ("toggle", 2) where PanelKind(rawValue: arguments[1]) != nil,
             ("timer", 2) where Int(arguments[1]).map { $0 > 0 } ?? (arguments[1] == "stop"),
             ("snapshot", 2), ("island", 1), ("quit", 1):
            var sent = arguments
            if command == "snapshot" { sent[1] = URL(fileURLWithPath: sent[1]).path }
            DistributedNotificationCenter.default().postNotificationName(channel, object: sent.joined(separator: "\n"), deliverImmediately: true)
            exit(0)
        case ("position", 1):
            Settings.shared.load()
            NSScreen.screens.forEach { print("\($0.localizedName): \(Settings.shared.side(of: $0).rawValue)") }
            exit(0)
        case ("login", 1),
             ("login", 2) where ["on", "off"].contains(arguments[1]):
            let app = SMAppService.mainApp
            do {
                if arguments.last == "on" { try app.register() } else if arguments.last == "off" { try app.unregister() }
            } catch { print("could not change it: \(error.localizedDescription)") }
            switch app.status {
            case .enabled: print("on")
            case .requiresApproval: print("waiting for your OK in System Settings > General > Login Items")
            default: print("off")
            }
            exit(0)
        default:
            print("usage: islet [layout [\(layouts.joined(separator: "|"))|next] | position [\(sides.joined(separator: "|")) [all]] | toggle <\(PanelKind.allCases.map(\.rawValue).joined(separator: "|"))> | island | timer <minutes|stop> | snapshot <file> | login [on|off] | quit]")
            exit(2)
        }
    }

    if NSRunningApplication.runningApplications(withBundleIdentifier: "local.islet").contains(where: { $0 != .current }) {
        print("islet is already running")
        exit(1)
    }
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate // kept alive by run(), which never returns
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.run()
}
