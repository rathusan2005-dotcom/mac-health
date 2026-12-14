import Foundation
import MacHealthCore
import Observation

enum DustyAgePreset: Int, CaseIterable, Identifiable {
    case days30 = 30
    case days90 = 90
    case months6 = 180

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .days30: return "30d"
        case .days90: return "90d"
        case .months6: return "6m"
        }
    }

    var appDays: Int { rawValue }
    var downloadDays: Int {
        switch self {
        case .days30: return 30
        case .days90: return 30
        case .months6: return 90
        }
    }
}

enum CleanupActionSheet: Identifiable {
    case caches(CleanupResponse)
    case snapshots(SnapshotResponse)
    case trash(String)
    case orphans([CleanupItem])
    case downloads([LargeDownload])
    case dusty([DustyItem])

    var id: String {
        switch self {
        case .caches: return "caches"
        case .snapshots: return "snapshots"
        case .trash: return "trash"
        case .orphans: return "orphans"
        case .downloads: return "downloads"
        case .dusty: return "dusty"
        }
    }
}

@MainActor
@Observable
final class MacHealthViewModel {
    private let runner = MacHealthRunner()
    private let dustyScanner = DustyItemScanner()
    private let trashService = CollectorTrashService()
    private var dustyScanID = UUID()
    private var isLoadingPreview = false
    private var hasStartedInitialRefresh = false

    var report: AuditReport?
    var cachePreview: CleanupResponse?
    var orphanPreview: CleanupResponse?
    var snapshotPreview: SnapshotResponse?
    var dustyReport: DustyReport?
    var dustyPreset: DustyAgePreset = .days90

    var selectedOrphanTargets: Set<String> = []
    var selectedDownloadPaths: Set<String> = []
    var selectedDustyIDs: Set<String> = []

    var isScanning = false
    var isApplying = false
    var lastScanDate: Date?
    var errorMessage: String?
    var statusBanner: String?
    var activeSheet: CleanupActionSheet?

    var isShowingCachedData: Bool {
        report != nil && isScanning
    }

    init() {
        loadCachedAudit()
    }

    func refreshOnLaunchIfNeeded() async {
        guard !hasStartedInitialRefresh else { return }
        hasStartedInitialRefresh = true
        await refreshAll()
    }

    func refreshAll() async {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        do {
            async let auditTask = runner.runAudit()
            async let cacheTask = runner.previewCaches()
            async let orphanTask = runner.previewOrphans()
            async let snapTask = runner.previewSnapshots()

            let (audit, caches, orphans, snaps) = try await (auditTask, cacheTask, orphanTask, snapTask)
            self.report = audit
            self.cachePreview = caches
            self.orphanPreview = orphans
            self.snapshotPreview = snaps
            self.lastScanDate = Date()
            saveCachedAudit(audit)

            let validOrphans = Set(orphans.items.map(\.displayName))
            self.selectedOrphanTargets = self.selectedOrphanTargets.intersection(validOrphans)
            let validDownloads = Set(audit.downloadsLarge.map(\.path))
            self.selectedDownloadPaths = self.selectedDownloadPaths.intersection(validDownloads)
        } catch {
            self.errorMessage = error.localizedDescription
        }
        await refreshDustyItems()
        isScanning = false
    }

    func refreshDustyItems() async {
        let scanID = UUID()
        dustyScanID = scanID
        let preset = dustyPreset
        let scanner = dustyScanner
        let result = await Task.detached(priority: .utility) {
            scanner.scan(appThresholdDays: preset.appDays, downloadThresholdDays: preset.downloadDays)
        }.value
        guard self.dustyScanID == scanID else { return }
        self.dustyReport = result
        let validIDs = Set((result.unusedApps + result.staleDownloads).map(\.id))
        self.selectedDustyIDs = self.selectedDustyIDs.intersection(validIDs)
    }

    func setDustyPreset(_ preset: DustyAgePreset) async {
        guard dustyPreset != preset else { return }
        dustyPreset = preset
        await refreshDustyItems()
    }

    func toggleDusty(_ id: String) {
        if selectedDustyIDs.contains(id) {
            selectedDustyIDs.remove(id)
        } else {
            selectedDustyIDs.insert(id)
        }
    }

    func openDustySheet() {
        guard !isApplying, let dusty = dustyReport else { return }
        let items = (dusty.unusedApps + dusty.staleDownloads).filter { selectedDustyIDs.contains($0.id) }
        guard !items.isEmpty else { return }
        self.activeSheet = .dusty(items)
    }

    func toggleOrphan(_ name: String) {
        if selectedOrphanTargets.contains(name) {
            selectedOrphanTargets.remove(name)
        } else {
            selectedOrphanTargets.insert(name)
        }
    }

    func toggleDownload(_ path: String) {
        if selectedDownloadPaths.contains(path) {
            selectedDownloadPaths.remove(path)
        } else {
            selectedDownloadPaths.insert(path)
        }
    }

    func openCachesSheet() async {
        guard !isApplying, !isLoadingPreview else { return }
        isLoadingPreview = true
        defer { isLoadingPreview = false }
        do {
            let preview = try await runner.previewCaches()
            guard !isApplying else { return }
            self.cachePreview = preview
            self.activeSheet = .caches(preview)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func openSnapshotsSheet() async {
        guard !isApplying, !isLoadingPreview else { return }
        isLoadingPreview = true
        defer { isLoadingPreview = false }
        do {
            let preview = try await runner.previewSnapshots()
            guard !isApplying else { return }
            self.snapshotPreview = preview
            self.activeSheet = .snapshots(preview)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func openTrashSheet() {
        guard !isApplying else { return }
        let size = report?.trashSizeHuman ?? "0 B"
        self.activeSheet = .trash(size)
    }

    func openOrphansSheet() {
        guard !isApplying else { return }
        let items = (orphanPreview?.items ?? []).filter { selectedOrphanTargets.contains($0.displayName) }
        guard !items.isEmpty else { return }
        self.activeSheet = .orphans(items)
    }

    func openDownloadsSheet() {
        guard !isApplying else { return }
        let items = (report?.downloadsLarge ?? []).filter { selectedDownloadPaths.contains($0.path) }
        guard !items.isEmpty else { return }
        self.activeSheet = .downloads(items)
    }

    func confirmActiveSheet() async {
        guard let sheet = activeSheet, !isApplying else { return }
        isApplying = true
        errorMessage = nil
        var shouldRefresh = false
        do {
            switch sheet {
            case .caches:
                let res = try await runner.applyCaches()
                statusBanner = "Cleaned caches (\(res.totalFreed ?? "done"))"
            case .snapshots:
                let res = try await runner.applySnapshots()
                statusBanner = "Pruned \(res.count) APFS snapshot(s)"
            case .trash:
                let res = try await runner.emptyTrash()
                statusBanner = res.message ?? "Emptied Finder Trash"
            case .orphans(let items):
                let targets = items.map(\.displayName)
                let res = try await runner.applyOrphans(targets: targets)
                statusBanner = "Removed \(targets.count) orphaned folder(s) (\(res.totalFreed ?? "done"))"
                selectedOrphanTargets.removeAll()
            case .downloads(let items):
                try await runner.deleteDownloads(items.map(\.path))
                statusBanner = "Moved \(items.count) installer(s) to Trash"
                selectedDownloadPaths.removeAll()
            case .dusty(let items):
                let res = await trashService.trash(nodes: items.map(\.asDiskNode))
                if !res.trashedURLs.isEmpty {
                    let count = res.trashedURLs.count
                    statusBanner = "Moved \(count) dusty item\(count == 1 ? "" : "s") (\(DiskNode.formatBytes(res.reclaimedBytes))) to Trash"
                    let trashedPaths = Set(res.trashedURLs.map { $0.standardizedFileURL.path })
                    selectedDustyIDs.subtract(trashedPaths)
                }
                if !res.failures.isEmpty {
                    errorMessage = res.failures.prefix(2).map { "\($0.url.lastPathComponent): \($0.message)" }.joined(separator: " • ")
                }
            }
            activeSheet = nil
            shouldRefresh = true
        } catch {
            errorMessage = error.localizedDescription
        }
        isApplying = false
        if shouldRefresh {
            await refreshAll()
        }
    }

    private static var cacheURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/com.rath.MacHealth/last-audit.json")
    }

    private func loadCachedAudit() {
        let url = Self.cacheURL
        guard let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode(AuditReport.self, from: data)
        else { return }
        self.report = cached
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let modDate = attrs[.modificationDate] as? Date
        {
            self.lastScanDate = modDate
        }
    }

    private func saveCachedAudit(_ audit: AuditReport) {
        let url = Self.cacheURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if let data = try? JSONEncoder().encode(audit) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
