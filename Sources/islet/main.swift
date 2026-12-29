import SwiftUI

// islet                     run the shell
// islet layout [name|next]  switch the layout, or print it
// islet toggle <panel>      open or close a panel on the main screen
// islet snapshot <file>     draw the shell's windows into a PNG (needs no permission)
// islet colors              make the colours from the wallpaper anew
// islet quit
MainActor.assumeIsolated {
    let arguments = Array(CommandLine.arguments.dropFirst())

    if let command = arguments.first {
        let layouts = LayoutKind.allCases.map(\.rawValue)
        switch (command, arguments.count) {
        case ("layout", 1):
            let data = try? Data(contentsOf: Settings.file)
            print((data.flatMap { try? JSONDecoder().decode(Config.self, from: $0) } ?? Config()).layout.rawValue)
            exit(0)
        case ("layout", 2) where layouts.contains(arguments[1]) || arguments[1] == "next",
             ("toggle", 2) where PanelKind(rawValue: arguments[1]) != nil,
             ("snapshot", 2), ("colors", 1), ("quit", 1):
            var sent = arguments
            if command == "snapshot" { sent[1] = URL(fileURLWithPath: sent[1]).path }
            DistributedNotificationCenter.default().postNotificationName(channel, object: sent.joined(separator: "\n"), deliverImmediately: true)
            exit(0)
        default:
            print("usage: islet [layout [\(layouts.joined(separator: "|"))|next] | toggle <\(PanelKind.allCases.map(\.rawValue).joined(separator: "|"))> | colors | snapshot <file> | quit]")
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
