import Foundation
import IOKit

/// The last minute of how busy the Mac is: processor, graphics, memory, power drawn and network
/// traffic, once a second. Measured only while the hub's monitor page is open; the minute before
/// is kept for the next time.
@MainActor @Observable final class SystemMonitor {
    static let shared = SystemMonitor()
    nonisolated static let length = 60 // samples kept

    struct Sample { var cpu, memory: Double; var gpu, watts: Double?; var down, up: Double } // shares 0...1, watts, bytes a second
    private(set) var samples: [Sample] = []
    @ObservationIgnored private let load = Load()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var bytes: (down: UInt64, up: UInt64, at: Date)?

    func start() {
        watchers += 1
        guard task == nil else { return }
        load.measure() // the processor is measured between two calls: this is the first
        bytes = nil
        _ = Self.traffic().map { bytes = ($0.down, $0.up, Date()) }
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.sample()
            }
        }
    }

    func stop() {
        watchers = max(watchers - 1, 0)
        guard watchers == 0 else { return }
        task?.cancel()
        task = nil
    }

    private func sample() {
        load.measure()
        var down = 0.0, up = 0.0
        if let now = Self.traffic() {
            let date = Date()
            if let before = bytes, now.down >= before.down, now.up >= before.up { // the counters can wrap round
                let seconds = max(date.timeIntervalSince(before.at), 0.1)
                down = Double(now.down - before.down) / seconds
                up = Double(now.up - before.up) / seconds
            }
            bytes = (now.down, now.up, date)
        }
        samples.append(Sample(cpu: load.cpu, memory: load.memory, gpu: Self.gpu(), watts: Self.watts(), down: down, up: up))
        if samples.count > Self.length { samples.removeFirst(samples.count - Self.length) }
    }

    /// The whole Mac's power draw, from the battery's gauge. Nil without a battery.
    private static func watts() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func value(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
        if let telemetry = value("PowerTelemetryData") as? [String: Any], let load = telemetry["SystemLoad"] as? Int, load > 0 {
            return Double(load) / 1000 // milliwatts
        }
        // Older Macs: what leaves the battery
        guard let amperage = value("InstantAmperage") as? Int, let voltage = value("Voltage") as? Int, amperage < 0 else { return nil }
        return Double(-amperage) * Double(voltage) / 1_000_000
    }

    /// How busy the graphics processor is
    private static func gpu() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var busiest: Double?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any], let percent = stats["Device Utilization %"] as? Int else { continue }
            busiest = max(busiest ?? 0, Double(percent) / 100)
        }
        return busiest
    }

    /// Bytes in and out so far, over the Wi-Fi and Ethernet ports
    private static func traffic() -> (down: UInt64, up: UInt64)? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var down: UInt64 = 0, up: UInt64 = 0
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let item = entry.pointee
            guard let address = item.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK), let data = item.ifa_data,
                  String(cString: item.ifa_name).hasPrefix("en"), item.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            let counts = data.assumingMemoryBound(to: if_data.self).pointee
            down += UInt64(counts.ifi_ibytes)
            up += UInt64(counts.ifi_obytes)
        }
        return (down, up)
    }
}
