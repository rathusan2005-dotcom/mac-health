import Foundation

public struct AuditReport: Codable, Sendable {
    public let uptimeRaw: String
    public let df: String
    public let apfsData: String
    public let snapshots: SnapshotSummary
    public let downloadsLarge: [LargeDownload]
    public let trashSizeHuman: String
    public let topCaches: [CacheDirectory]
    public let topAppSupport: [CacheDirectory]
    public let swapUsage: String
    public let topMemoryApps: [ProcessMemoryInfo]
    public let adobeShield: AdobeShieldStatus
    public let icloud: ICloudStatus
    public let hardware: HardwareStatus

    enum CodingKeys: String, CodingKey {
        case uptimeRaw = "uptime_raw"
        case df
        case apfsData = "apfs_data"
        case snapshots
        case downloadsLarge = "downloads_large"
        case trashSizeHuman = "trash_size_human"
        case topCaches = "top_caches"
        case topAppSupport = "top_app_support"
        case swapUsage = "swap_usage"
        case topMemoryApps = "top_memory_apps"
        case adobeShield = "adobe_shield"
        case icloud
        case hardware
    }

    public var batterySummary: String {
        let lines = hardware.battery.components(separatedBy: .newlines)
        var condition = ""
        var capacity = ""
        var cycles = ""
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Condition:") {
                condition = trimmed.replacingOccurrences(of: "Condition:", with: "").trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Maximum Capacity:") {
                capacity = trimmed.replacingOccurrences(of: "Maximum Capacity:", with: "").trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Cycle Count:") {
                cycles = trimmed.replacingOccurrences(of: "Cycle Count:", with: "").trimmingCharacters(in: .whitespaces)
            }
        }
        let parts = [
            condition.isEmpty ? nil : condition,
            capacity.isEmpty ? nil : capacity,
            cycles.isEmpty ? nil : "\(cycles) cycles",
        ].compactMap { $0 }
        return parts.isEmpty ? "AC / Unknown" : parts.joined(separator: " · ")
    }
}

public struct SnapshotSummary: Codable, Sendable {
    public let count: Int
    public let items: [String]
}

public struct LargeDownload: Codable, Sendable, Identifiable {
    public let path: String
    public let size: String

    public var id: String { path }
    public var fileName: String { (path as NSString).lastPathComponent }
}

public struct CacheDirectory: Codable, Sendable, Identifiable {
    public let name: String
    public let path: String
    public let sizeBytes: Int64
    public let sizeHuman: String

    public var id: String { path }

    enum CodingKeys: String, CodingKey {
        case name
        case path
        case sizeBytes = "size_bytes"
        case sizeHuman = "size_human"
    }
}

public struct ProcessMemoryInfo: Codable, Sendable, Identifiable {
    public let app: String
    public let ramMb: String
    public let memPct: String
    public let cpu: String
    public let processes: Int

    public var id: String { app }

    enum CodingKeys: String, CodingKey {
        case app
        case ramMb = "ram_mb"
        case memPct = "mem_pct"
        case cpu
        case processes
    }
}

public struct AdobeShieldStatus: Codable, Sendable {
    public let dtBlockScriptExists: Bool
    public let dtBlockDaemonExists: Bool
    public let agmAntiPiracyInstalled: Bool
    public let agmCurrentlyRunning: Bool

    enum CodingKeys: String, CodingKey {
        case dtBlockScriptExists = "dt_block_script_exists"
        case dtBlockDaemonExists = "dt_block_daemon_exists"
        case agmAntiPiracyInstalled = "agm_anti_piracy_installed"
        case agmCurrentlyRunning = "agm_currently_running"
    }

    public var isProtected: Bool {
        dtBlockScriptExists && dtBlockDaemonExists && !agmCurrentlyRunning
    }
}

public struct ICloudStatus: Codable, Sendable {
    public let exists: Bool
    public let localSizeHuman: String
    public let cloudTrashSizeHuman: String
    public let syncStatus: String

    enum CodingKeys: String, CodingKey {
        case exists
        case localSizeHuman = "local_size_human"
        case cloudTrashSizeHuman = "cloud_trash_size_human"
        case syncStatus = "sync_status"
    }
}

public struct HardwareStatus: Codable, Sendable {
    public let battery: String
}

public struct CleanupItem: Codable, Sendable, Identifiable {
    public let target: String
    public let status: String
    public let freed: String
    public let bytes: Int64?

    public var id: String { target }
    public var displayName: String { (target as NSString).lastPathComponent }
}

public struct CleanupResponse: Codable, Sendable {
    public let action: String
    public let dryRun: Bool?
    public let totalFreed: String?
    public let items: [CleanupItem]

    enum CodingKeys: String, CodingKey {
        case action
        case dryRun = "dry_run"
        case totalFreed = "total_freed"
        case items
    }
}

public struct SnapshotItem: Codable, Sendable, Identifiable {
    public let snapshot: String
    public let status: String

    public var id: String { snapshot }
}

public struct SnapshotResponse: Codable, Sendable {
    public let action: String
    public let dryRun: Bool?
    public let count: Int
    public let items: [SnapshotItem]

    enum CodingKeys: String, CodingKey {
        case action
        case dryRun = "dry_run"
        case count
        case items
    }
}

public struct TrashResponse: Codable, Sendable {
    public let action: String
    public let status: String
    public let message: String?
}

public struct DiskMetrics: Sendable {
    public let usedGB: Double
    public let freeGB: Double
    public let totalGB: Double

    public var usedRatio: Double {
        guard totalGB > 0 else { return 0 }
        return min(max(usedGB / totalGB, 0), 1)
    }

    public static func parse(apfsData: String) -> DiskMetrics {
        let usedGB = extractNumber(after: "Volume Used Space:", in: apfsData) ?? 0
        let freeGB = extractNumber(after: "Container Free Space:", in: apfsData) ?? 0
        return DiskMetrics(usedGB: usedGB, freeGB: freeGB, totalGB: usedGB + freeGB)
    }

    private static func extractNumber(after prefix: String, in text: String) -> Double? {
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(prefix) else { continue }
            let rest = trimmed.replacingOccurrences(of: prefix, with: "").trimmingCharacters(in: .whitespaces)
            let parts = rest.split(separator: " ")
            if let numStr = parts.first, let value = Double(numStr) {
                if parts.count > 1, parts[1].uppercased().hasPrefix("TB") {
                    return value * 1000.0
                }
                return value
            }
        }
        return nil
    }
}

public struct UptimeMetrics: Sendable {
    public let summary: String
    public let loadAverage: String
    public let recommendRestart: Bool

    public static func parse(uptimeRaw: String) -> UptimeMetrics {
        var summary = "Active"
        var days = 0
        if let daysMatch = uptimeRaw.range(of: #"up\s+(\d+)\s+days?,\s+(\d+):(\d+)"#, options: .regularExpression) {
            let slice = String(uptimeRaw[daysMatch])
            let nums = slice.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if nums.count >= 2 {
                days = Int(nums[0]) ?? 0
                summary = "\(days)d \(nums[1])h"
            }
        } else if let hmMatch = uptimeRaw.range(of: #"up\s+(\d+):(\d+)"#, options: .regularExpression) {
            let slice = String(uptimeRaw[hmMatch])
            let nums = slice.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if nums.count >= 2 {
                summary = "\(nums[0])h \(nums[1])m"
            }
        } else if let minMatch = uptimeRaw.range(of: #"up\s+(\d+)\s+mins?"#, options: .regularExpression) {
            let slice = String(uptimeRaw[minMatch])
            let nums = slice.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let m = nums.first {
                summary = "\(m)m"
            }
        }

        var loadAvg = "—"
        if let loadRange = uptimeRaw.range(of: #"load averages?:\s*([\d.]+)"#, options: .regularExpression) {
            let slice = String(uptimeRaw[loadRange])
            if let last = slice.split(separator: " ").last {
                loadAvg = String(last)
            }
        }

        return UptimeMetrics(summary: summary, loadAverage: loadAvg, recommendRestart: days >= 14)
    }
}

public struct SwapMetrics: Sendable {
    public let usedText: String

    public static func parse(swapUsage: String) -> SwapMetrics {
        if let range = swapUsage.range(of: #"used\s*=\s*([\d.]+\w+)"#, options: .regularExpression) {
            let slice = String(swapUsage[range])
            if let val = slice.split(separator: "=").last?.trimmingCharacters(in: .whitespaces) {
                return SwapMetrics(usedText: val)
            }
        }
        return SwapMetrics(usedText: "0 MB")
    }
}
