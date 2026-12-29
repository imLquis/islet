import AppKit
import CoreLocation
import CoreWLAN

/// Wi-Fi on and off, and the networks around. Asks only while the control center is open.
/// macOS tells the names of networks only to apps that may know the location.
@MainActor @Observable final class Wifi: NSObject, CLLocationManagerDelegate {
    static let shared = Wifi()
    struct Network: Identifiable, Equatable { let id: String; var level: Double; var known: Bool }
    private(set) var present = true
    private(set) var on = false
    private(set) var name: String?
    private(set) var networks: [Network] = []
    private(set) var scanning = false
    private(set) var joining: String?
    private(set) var allowed = false
    @ObservationIgnored private lazy var location: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        return manager
    }()

    func refresh() async {
        allowed = location.authorizationStatus == .authorizedAlways
        let now = await Task.detached { () -> (Bool, Bool, String?) in
            guard let wifi = CWWiFiClient.shared().interface() else { return (false, false, nil) }
            return (true, wifi.powerOn(), wifi.ssid())
        }.value
        if present != now.0 { present = now.0 }
        if on != now.1 { on = now.1 }
        if name != now.2 { name = now.2 }
        if !on, !networks.isEmpty { networks = [] }
    }

    func toggle() {
        let new = !on
        on = new // at once; refresh() corrects it if it failed
        Task {
            await Task.detached { try? CWWiFiClient.shared().interface()?.setPower(new) }.value
            await refresh()
        }
    }

    /// Takes a few seconds
    func scan() async {
        guard on, allowed, !scanning else { return }
        scanning = true
        let found = await Task.detached { () -> [Network] in
            guard let wifi = CWWiFiClient.shared().interface(), let all = try? wifi.scanForNetworks(withSSID: nil) else { return [] }
            let known = Set((wifi.configuration()?.networkProfiles.array as? [CWNetworkProfile] ?? []).compactMap(\.ssid))
            var best: [String: Network] = [:] // one name can have many stations
            for network in all {
                guard let ssid = network.ssid, !ssid.isEmpty else { continue }
                let level = min(max(Double(network.rssiValue + 90) / 40, 0), 1)
                if level >= best[ssid]?.level ?? 0 { best[ssid] = Network(id: ssid, level: level, known: known.contains(ssid)) }
            }
            return best.values.sorted { ($0.known ? 1 : 0, $0.level) > ($1.known ? 1 : 0, $1.level) }
        }.value
        scanning = false
        if !found.isEmpty { networks = found }
    }

    /// Joins without asking for a password. If macOS wants one, its own settings open.
    func join(_ network: Network) {
        guard network.id != name, joining == nil else { return }
        guard network.known else { return settings() }
        joining = network.id
        Task {
            let joined = await Task.detached { () -> Bool in
                guard let wifi = CWWiFiClient.shared().interface(),
                      let target = try? wifi.scanForNetworks(withName: network.id).max(by: { $0.rssiValue < $1.rssiValue }) else { return false }
                return (try? wifi.associate(to: target, password: nil)) != nil
            }.value
            joining = nil
            await refresh()
            if !joined { settings() }
        }
    }

    func settings() {
        Panels.shared.close()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!)
    }

    func allow() {
        if location.authorizationStatus == .notDetermined {
            NSApp.activate() // or the question stays behind the windows
            location.requestWhenInUseAuthorization()
        } else {
            Panels.shared.close()
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_: CLLocationManager) {
        Task { @MainActor in
            await refresh()
            if networks.isEmpty { await scan() }
        }
    }
}
