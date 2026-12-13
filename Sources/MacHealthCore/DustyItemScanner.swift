import CoreServices
import Foundation

public enum DustyCategory: String, Sendable, Equatable {
    case unusedApp
    case staleDownload
}

public struct DustyItem: Identifiable, Hashable, Sendable {
    public var id: String { url.standardizedFileURL.path }
    public let name: String
    public let url: URL
    public let sizeBytes: Int64
    public let lastUsedDate: Date?
    public let daysSinceUsed: Int?
    public let category: DustyCategory

    public init(
        name: String,
        url: URL,
        sizeBytes: Int64,
        lastUsedDate: Date?,
        daysSinceUsed: Int?,
        category: DustyCategory
    ) {
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.lastUsedDate = lastUsedDate
        self.daysSinceUsed = daysSinceUsed
        self.category = category
    }

    public var sizeHuman: String {
        DiskNode.formatBytes(sizeBytes)
    }

    public var ageDescription: String {
        guard let days = daysSinceUsed else { return "Never opened" }
        if days >= 365 {
            let years = days / 365
            return "\(years)y+ ago"
        }
        if days >= 30 {
            let months = days / 30
            return "\(months)mo ago"
        }
        return "\(days)d ago"
    }

    public var asDiskNode: DiskNode {
        DiskNode(
            name: name,
            url: url,
            sizeBytes: sizeBytes,
            isDirectory: category == .unusedApp,
            isPackage: category == .unusedApp,
            isProtected: false,
            protectionReason: nil,
            fileCount: 1,
            children: []
        )
    }
}

public struct DustyReport: Sendable, Equatable {
    public let unusedApps: [DustyItem]
    public let staleDownloads: [DustyItem]
    public let appThresholdDays: Int
    public let downloadThresholdDays: Int

    public init(
        unusedApps: [DustyItem],
        staleDownloads: [DustyItem],
        appThresholdDays: Int,
        downloadThresholdDays: Int
    ) {
        self.unusedApps = unusedApps
        self.staleDownloads = staleDownloads
        self.appThresholdDays = appThresholdDays
        self.downloadThresholdDays = downloadThresholdDays
    }

    public var totalUnusedAppsBytes: Int64 {
        unusedApps.reduce(0) { $0 + $1.sizeBytes }
    }

    public var totalStaleDownloadsBytes: Int64 {
        staleDownloads.reduce(0) { $0 + $1.sizeBytes }
    }
}

public struct DustyItemScanner: Sendable {
    public let vaultGuard: ProtectedVaultGuard
    private let lastUsedDateProvider: @Sendable (URL) -> Date?

    public init(
        vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard(),
        lastUsedDateProvider: (@Sendable (URL) -> Date?)? = nil
    ) {
        self.vaultGuard = vaultGuard
        self.lastUsedDateProvider = lastUsedDateProvider ?? { Self.spotlightLastUsedDate(for: $0) }
    }

    public func scan(
        applicationsDirectory: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
        downloadsDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true),
        appThresholdDays: Int = 90,
        downloadThresholdDays: Int = 30,
        now: Date = Date()
    ) -> DustyReport {
        let unusedApps = scanUnusedApps(
            in: applicationsDirectory,
            thresholdDays: appThresholdDays,
            now: now
        )
        let staleDownloads = scanStaleDownloads(
            in: downloadsDirectory,
            thresholdDays: downloadThresholdDays,
            now: now
        )
        return DustyReport(
            unusedApps: unusedApps,
            staleDownloads: staleDownloads,
            appThresholdDays: appThresholdDays,
            downloadThresholdDays: downloadThresholdDays
        )
    }

    private func scanUnusedApps(in directory: URL, thresholdDays: Int, now: Date) -> [DustyItem] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isPackageKey, .isDirectoryKey, .isSymbolicLinkKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [DustyItem] = []
        for url in urls {
            guard url.pathExtension.lowercased() == "app" else { continue }
            guard !vaultGuard.isProtected(url) else { continue }
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true { continue }
            if vaultGuard.containsProtectedDescendant(in: url) != nil { continue }

            let spotlightDate = lastUsedDateProvider(url)
            let days: Int?
            if let lastUsed = spotlightDate {
                let d = max(0, Int(now.timeIntervalSince(lastUsed) / 86400))
                guard d >= thresholdDays else { continue }
                days = d
            } else {
                // Never opened (or missing Spotlight date): check install/creation age so brand-new installs aren't flagged
                let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate)
                if let created, Int(now.timeIntervalSince(created) / 86400) < min(thresholdDays, 14) {
                    continue
                }
                days = nil
            }

            let size = Self.allocatedSize(of: url)
            results.append(
                DustyItem(
                    name: url.lastPathComponent,
                    url: url,
                    sizeBytes: size,
                    lastUsedDate: spotlightDate,
                    daysSinceUsed: days,
                    category: .unusedApp
                )
            )
        }
        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private func scanStaleDownloads(in directory: URL, thresholdDays: Int, now: Date) -> [DustyItem] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileSizeKey,
                .contentModificationDateKey,
                .creationDateKey,
            ],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [DustyItem] = []
        for url in urls {
            guard !vaultGuard.isProtected(url) else { continue }
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true { continue }
            // Also skip directories containing nested protected items
            if vaultGuard.containsProtectedDescendant(in: url) != nil { continue }

            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
            let lastTouched = lastUsedDateProvider(url) ?? vals?.contentModificationDate ?? vals?.creationDate
            guard let date = lastTouched else { continue }
            let days = max(0, Int(now.timeIntervalSince(date) / 86400))
            guard days >= thresholdDays else { continue }

            let size = Self.allocatedSize(of: url)
            results.append(
                DustyItem(
                    name: url.lastPathComponent,
                    url: url,
                    sizeBytes: size,
                    lastUsedDate: date,
                    daysSinceUsed: days,
                    category: .staleDownload
                )
            )
        }
        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    public static func spotlightLastUsedDate(for url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else {
            return nil
        }
        if let value = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date {
            return value
        }
        return nil
    }

    private static func allocatedSize(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let vals = try? url.resourceValues(forKeys: keys) else { return 0 }
        if vals.isDirectory != true {
            return Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
        }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: []
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let item as URL in enumerator {
            guard let itemVals = try? item.resourceValues(forKeys: keys) else { continue }
            if itemVals.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if itemVals.isDirectory != true {
                total += Int64(itemVals.totalFileAllocatedSize ?? itemVals.fileSize ?? 0)
            }
        }
        return total
    }
}
