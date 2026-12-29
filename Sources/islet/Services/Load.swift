import Foundation

/// How busy the Mac is. Measured only when asked, which the dashboard does while it is open.
@MainActor @Observable final class Load {
    private(set) var cpu = 0.0 // 0...1, as are memory and disk
    private(set) var memory = 0.0
    private(set) var disk = 0.0
    private(set) var memoryUsed: Int64 = 0 // bytes
    private(set) var diskFree: Int64 = 0
    @ObservationIgnored private var ticks: (busy: UInt32, all: UInt32)?
    private static let host = mach_host_self()

    func measure() {
        measureCPU()
        measureMemory()
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        if let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
           let free = values.volumeAvailableCapacityForImportantUsage, let total = values.volumeTotalCapacity, total > 0 {
            diskFree = free
            disk = 1 - Double(free) / Double(total)
        }
    }

    /// Since the last call
    private func measureCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(Self.host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return }
        let (user, system, idle, nice) = info.cpu_ticks, busy = user &+ system &+ nice, all = busy &+ idle
        if let ticks, all != ticks.all { cpu = Double(busy &- ticks.busy) / Double(all &- ticks.all) }
        ticks = (busy, all)
    }

    /// As Activity Monitor counts "Memory Used"
    private func measureMemory() {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(Self.host, HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return }
        let pages = Int64(info.internal_page_count) - Int64(info.purgeable_count) + Int64(info.wire_count) + Int64(info.compressor_page_count)
        memoryUsed = pages * Int64(getpagesize())
        memory = Double(memoryUsed) / Double(ProcessInfo.processInfo.physicalMemory)
    }
}
