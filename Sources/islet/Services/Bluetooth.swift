import AppKit
import IOBluetooth

/// Bluetooth on and off, and the paired devices. Asks only while the control center is open.
@MainActor @Observable final class Bluetooth: NSObject {
    static let shared = Bluetooth()
    struct Device: Identifiable, Equatable { let id, name, symbol: String; let input, connected: Bool }
    private(set) var on = false
    private(set) var devices: [Device] = []
    private(set) var busy: String?
    /// The mouse or keyboard that would go too. Set by the first click, a second one goes on.
    private(set) var warning: String?
    var connected: [Device] { devices.filter(\.connected) }

    func refresh() {
        let now = Self.getPower?() == 1
        if now != on { on = now }
        let paired = now ? IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [] : []
        let inputs = now ? Self.inputs() : [:]
        let list = paired.map { device in
            let id = device.addressString ?? "", name = device.name ?? "Unknown"
            let input = device.isConnected() ? inputs[name] ?? inputs[id] : nil
            let symbol = switch device.deviceClassMajor {
            case _ where input != nil: input!
            case 1: "laptopcomputer"
            case 2: "iphone"
            case 4: "headphones"
            case 5: "keyboard.fill"
            default: "dot.radiowaves.right"
            }
            return Device(id: id, name: name, symbol: symbol, input: input != nil, connected: device.isConnected())
        }.sorted { ($0.connected ? 0 : 1, $0.name) < ($1.connected ? 0 : 1, $1.name) }
        if list != devices { devices = list }
    }

    /// Symbols of the mice and keyboards connected through Bluetooth, by name and by address.
    /// Low Energy devices do not say what they are when asked over Bluetooth itself.
    static func inputs() -> [String: String] {
        var found: [String: String] = [:], all: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &all) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(all) }
        while case let device = IOIteratorNext(all), device != 0 {
            defer { IOObjectRelease(device) }
            func read(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(device, key as CFString, nil, 0)?.takeRetainedValue() }
            guard (read("Transport") as? String)?.hasPrefix("Bluetooth") == true else { continue }
            let uses = (read("DeviceUsagePairs") as? [[String: Int]] ?? []).filter { $0["DeviceUsagePage"] == 1 }.compactMap { $0["DeviceUsage"] }
            // Many mice also say keyboard, for their extra buttons
            guard let symbol = uses.contains(2) ? "computermouse.fill" : uses.contains(6) ? "keyboard.fill" : nil else { continue }
            for key in ["Product", "SerialNumber", "DeviceAddress"] {
                if let name = read(key) as? String, !name.isEmpty { found[key == "Product" ? name : name.lowercased().replacing(":", with: "-")] = symbol }
            }
        }
        return found
    }

    func toggle() {
        // Also one that matches no paired device: better to ask once too often
        if on, warning == nil, let input = connected.first(where: \.input)?.name ?? Self.inputs().keys.first {
            return warn(input)
        }
        warning = nil
        on.toggle()
        Self.setPower?(on ? 1 : 0)
        Task { try? await Task.sleep(for: .seconds(1.5)); refresh() } // it takes a moment
    }

    private func warn(_ name: String) {
        warning = name
        Task { try? await Task.sleep(for: .seconds(4)); warning = nil }
    }

    func toggle(_ device: Device) {
        if device.connected, device.input, warning != device.name { return warn(device.name) }
        warning = nil
        guard busy == nil, let found = IOBluetoothDevice(addressString: device.id) else { return }
        busy = device.id
        if device.connected { found.closeConnection() } else { found.openConnection(self) }
        Task {
            for _ in 0..<16 where busy == device.id { // until it answers, 8 seconds at most
                try? await Task.sleep(for: .milliseconds(500))
                if found.isConnected() != device.connected { break }
            }
            busy = nil
            refresh()
        }
    }

    @objc nonisolated func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        Task { @MainActor in busy = nil; refresh() }
    }

    /// No public way to do this
    private typealias Get = @convention(c) () -> Int32
    private typealias Set = @convention(c) (Int32) -> Void
    private static let library = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY)
    private static let getPower = library.flatMap { dlsym($0, "IOBluetoothPreferenceGetControllerPowerState") }.map { unsafeBitCast($0, to: Get.self) }
    private static let setPower = library.flatMap { dlsym($0, "IOBluetoothPreferenceSetControllerPowerState") }.map { unsafeBitCast($0, to: Set.self) }
}
