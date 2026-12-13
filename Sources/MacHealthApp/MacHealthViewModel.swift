import Foundation
import MacHealthCore
import Observation

enum CleanupActionSheet: Identifiable {
    case caches(CleanupResponse)
    case snapshots(SnapshotResponse)
    case trash(String)
    case orphans([CleanupItem])
    case downloads([LargeDownload])

    var id: String {
        switch self {
        case .caches: return "caches"
        case .snapshots: return "snapshots"
        case .trash: return "trash"
        case .orphans: return "orphans"
        case .downloads: return "downloads"
        }
    }
}

@MainActor
@Observable
final class MacHealthViewModel {
    private let runner = MacHealthRunner()

    var report: AuditReport?
    var cachePreview: CleanupResponse?
    var orphanPreview: CleanupResponse?
    var snapshotPreview: SnapshotResponse?

    var selectedOrphanTargets: Set<String> = []
    var selectedDownloadPaths: Set<String> = []

    var isScanning = false
    var isApplying = false
    var lastScanDate: Date?
    var errorMessage: String?
    var statusBanner: String?
    var activeSheet: CleanupActionSheet?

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

            let validOrphans = Set(orphans.items.map(\.displayName))
            self.selectedOrphanTargets = self.selectedOrphanTargets.intersection(validOrphans)
            let validDownloads = Set(audit.downloadsLarge.map(\.path))
            self.selectedDownloadPaths = self.selectedDownloadPaths.intersection(validDownloads)
        } catch {
            self.errorMessage = error.localizedDescription
        }
        isScanning = false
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
        guard !isApplying else { return }
        do {
            let preview = try await runner.previewCaches()
            self.cachePreview = preview
            self.activeSheet = .caches(preview)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func openSnapshotsSheet() async {
        guard !isApplying else { return }
        do {
            let preview = try await runner.previewSnapshots()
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
}
