import AppKit
import Darwin
import Foundation
import Observation

struct StatSample: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

struct ProcessUsage: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    let memory: UInt64
    let app: NSRunningApplication
}

/// Live CPU, memory and disk figures, refreshed every two seconds.
@Observable @MainActor
final class SystemStats {
    var cpuUsage: Double = 0
    var memoryUsed: UInt64 = 0
    let memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var diskTotal: Int64 = 0
    var diskFree: Int64 = 0
    var topApps: [ProcessUsage] = []
    /// Last two minutes of samples, for the live charts.
    var cpuHistory: [StatSample] = []
    var memoryHistory: [StatSample] = []
    private let historyLength = 60

    var memoryFraction: Double { memoryTotal == 0 ? 0 : Double(memoryUsed) / Double(memoryTotal) }
    var diskUsedFraction: Double { diskTotal == 0 ? 0 : Double(diskTotal - diskFree) / Double(diskTotal) }

    private var previousTicks: (used: UInt64, total: UInt64)?
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        cpuUsage = sampleCPU()
        memoryUsed = sampleMemory()
        sampleDisk()
        topApps = sampleTopApps()
        let now = Date()
        cpuHistory = (cpuHistory + [StatSample(date: now, value: cpuUsage)]).suffix(historyLength)
        memoryHistory = (memoryHistory + [StatSample(date: now, value: memoryFraction)]).suffix(historyLength)
    }

    private func sampleCPU() -> Double {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return cpuUsage }
        let user = UInt64(load.cpu_ticks.0), system = UInt64(load.cpu_ticks.1)
        let idle = UInt64(load.cpu_ticks.2), nice = UInt64(load.cpu_ticks.3)
        let used = user + system + nice
        let total = used + idle
        defer { previousTicks = (used, total) }
        guard let prev = previousTicks, total > prev.total else { return 0 }
        return Double(used - prev.used) / Double(total - prev.total)
    }

    /// Matches Activity Monitor's "Memory Used": app memory + wired + compressed.
    private func sampleMemory() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return memoryUsed }
        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    private func sampleDisk() {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return }
        diskTotal = Int64(v.volumeTotalCapacity ?? 0)
        diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
    }

    private func sampleTopApps() -> [ProcessUsage] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPID }
            .compactMap { app -> ProcessUsage? in
                var info = rusage_info_v4()
                let result = withUnsafeMutablePointer(to: &info) {
                    $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                        proc_pid_rusage(app.processIdentifier, RUSAGE_INFO_V4, $0)
                    }
                }
                guard result == 0 else { return nil }
                return ProcessUsage(
                    id: app.processIdentifier,
                    name: app.localizedName ?? "Unknown",
                    icon: app.icon,
                    memory: info.ri_phys_footprint,
                    app: app
                )
            }
            .sorted { $0.memory > $1.memory }
            .prefix(10)
            .map { $0 }
    }
}
