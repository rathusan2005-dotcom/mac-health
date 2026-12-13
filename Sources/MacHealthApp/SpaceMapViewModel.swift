import Foundation
import MacHealthCore
import Observation

@MainActor
@Observable
final class SpaceMapViewModel {
    private let scanner = DiskScanner()
    private let trashService = CollectorTrashService()
    private var scanTask: Task<Void, Never>?
    private var activeScanID = UUID()

    var scope: ScanScope = .keyAreas
    var rootNode: DiskNode?
    var zoomStack: [DiskNode] = []
    var hoveredNodeID: URL?
    var stagedNodes: [DiskNode] = []

    var isScanning = false
    var progress: ScanProgress?
    var skippedCount = 0

    var showCollectorSheet = false
    var isTrashing = false
    var statusBanner: String?
    var errorMessage: String?

    var currentNode: DiskNode? {
        zoomStack.last ?? rootNode
    }

    var breadcrumbs: [DiskNode] {
        guard let root = rootNode else { return [] }
        if zoomStack.isEmpty {
            return [root]
        }
        return [root] + zoomStack
    }

    var canZoomOut: Bool {
        !zoomStack.isEmpty
    }

    var stagedTotalBytes: Int64 {
        stagedNodes.reduce(0) { $0 + $1.sizeBytes }
    }

    var stagedTotalHuman: String {
        DiskNode.formatBytes(stagedTotalBytes)
    }

    func startScanIfNeeded() {
        guard rootNode == nil, !isScanning else { return }
        startScan(scope: scope)
    }

    func startScan(scope newScope: ScanScope? = nil) {
        if let newScope {
            scope = newScope
        }
        scanTask?.cancel()
        let scanID = UUID()
        activeScanID = scanID
        isScanning = true
        progress = nil
        errorMessage = nil
        hoveredNodeID = nil
        zoomStack = []

        let activeScope = scope
        scanTask = Task {
            do {
                let result = try await scanner.scan(scope: activeScope) { [weak self] update in
                    Task { @MainActor in
                        guard let self, self.activeScanID == scanID else { return }
                        self.progress = update
                    }
                }
                guard !Task.isCancelled, self.activeScanID == scanID else { return }
                self.rootNode = result.root
                self.skippedCount = result.skippedCount
                self.zoomStack = []
                self.isScanning = false
            } catch is CancellationError {
                guard self.activeScanID == scanID else { return }
                self.isScanning = false
            } catch {
                guard self.activeScanID == scanID else { return }
                self.errorMessage = error.localizedDescription
                self.isScanning = false
            }
        }
    }

    func cancelScan() {
        activeScanID = UUID()
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        progress = nil
    }

    func zoomIn(to node: DiskNode) {
        guard node.isDirectory, !node.isPackage, !node.children.isEmpty else { return }
        if let current = currentNode, current.id == node.id { return }
        hoveredNodeID = nil
        zoomStack.append(node)
    }

    func zoomOut() {
        guard !zoomStack.isEmpty else { return }
        hoveredNodeID = nil
        zoomStack.removeLast()
    }

    func zoomToBreadcrumb(_ node: DiskNode) {
        hoveredNodeID = nil
        if let root = rootNode, root.id == node.id {
            zoomStack = []
            return
        }
        if let idx = zoomStack.firstIndex(where: { $0.id == node.id }) {
            zoomStack = Array(zoomStack.prefix(through: idx))
        }
    }

    func isStaged(_ url: URL) -> Bool {
        let target = url.standardizedFileURL.path
        return stagedNodes.contains { $0.url.standardizedFileURL.path == target }
    }

    func stage(_ node: DiskNode) {
        guard !node.isProtected else {
            errorMessage = "Protected Vault: \(node.protectionReason ?? node.name) cannot be staged."
            return
        }
        let targetComponents = node.url.standardizedFileURL.pathComponents

        // Skip if already staged or if an ancestor is already staged
        for existing in stagedNodes {
            let existingComponents = existing.url.standardizedFileURL.pathComponents
            if existingComponents == targetComponents {
                return
            }
            if Self.isAncestor(existingComponents, of: targetComponents) {
                return
            }
        }

        // If staging a parent folder, remove any previously staged descendants to avoid double counting
        stagedNodes.removeAll { existing in
            Self.isAncestor(targetComponents, of: existing.url.standardizedFileURL.pathComponents)
        }
        stagedNodes.append(node)
    }

    func stageByPath(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        let targetURL = URL(fileURLWithPath: expanded).standardizedFileURL
        let targetPath = targetURL.path
        if let root = rootNode, let match = findNode(path: targetPath, in: root) {
            stage(match)
            return
        }
        // Fallback for Guided Actions pointing to a path outside the currently scanned Space Map root
        let vaultGuard = ProtectedVaultGuard()
        if let match = vaultGuard.protectionMatch(for: targetURL) ?? vaultGuard.containsProtectedDescendant(in: targetURL) {
            errorMessage = "Protected Vault: \(match.reason) cannot be staged."
            return
        }
        guard FileManager.default.fileExists(atPath: targetPath) else {
            errorMessage = "Path no longer exists: \(targetURL.lastPathComponent)"
            return
        }
        let vals = try? targetURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileSizeKey])
        let size = Int64(vals?.totalFileAllocatedSize ?? vals?.fileSize ?? 0)
        let node = DiskNode(
            name: targetURL.lastPathComponent,
            url: targetURL,
            sizeBytes: size,
            isDirectory: vals?.isDirectory ?? false,
            isPackage: vals?.isPackage ?? false,
            isProtected: false,
            protectionReason: nil,
            fileCount: 1,
            children: []
        )
        stage(node)
    }

    func unstage(_ id: URL) {
        let target = id.standardizedFileURL.path
        stagedNodes.removeAll { $0.url.standardizedFileURL.path == target }
    }

    func clearStaged() {
        stagedNodes.removeAll()
    }

    func confirmTrashStaged() async {
        guard !stagedNodes.isEmpty, !isTrashing else { return }
        isTrashing = true
        errorMessage = nil

        let itemsToTrash = stagedNodes
        let result = await trashService.trash(nodes: itemsToTrash)

        if !result.trashedURLs.isEmpty {
            let trashedPaths = Set(result.trashedURLs.map { $0.standardizedFileURL.path })
            stagedNodes.removeAll { trashedPaths.contains($0.url.standardizedFileURL.path) }

            if let root = rootNode {
                let updatedRoot = DiskTreeMutator.removing(urls: Set(result.trashedURLs), from: root)
                self.rootNode = updatedRoot
                rebuildZoomStack(from: updatedRoot)
            }

            let count = result.trashedURLs.count
            let freed = DiskNode.formatBytes(result.reclaimedBytes)
            statusBanner = "Moved \(count) item\(count == 1 ? "" : "s") (\(freed)) to Trash."
        }

        if !result.failures.isEmpty {
            let summary = result.failures.prefix(3).map { "\($0.url.lastPathComponent): \($0.message)" }.joined(separator: " • ")
            errorMessage = summary
        }

        isTrashing = false
        showCollectorSheet = false
    }

    private func rebuildZoomStack(from newRoot: DiskNode?) {
        guard let newRoot else {
            zoomStack = []
            return
        }
        var rebuilt: [DiskNode] = []
        var cursor = newRoot
        for oldNode in zoomStack {
            if let next = cursor.children.first(where: { $0.id == oldNode.id }) {
                rebuilt.append(next)
                cursor = next
            } else {
                break
            }
        }
        zoomStack = rebuilt
    }

    private func findNode(path: String, in node: DiskNode) -> DiskNode? {
        if node.url.standardizedFileURL.path == path {
            return node
        }
        for child in node.children {
            if let found = findNode(path: path, in: child) {
                return found
            }
        }
        return nil
    }

    private static func isAncestor(_ ancestor: [String], of descendant: [String]) -> Bool {
        guard descendant.count > ancestor.count else { return false }
        for idx in 0..<ancestor.count {
            if ancestor[idx] != descendant[idx] { return false }
        }
        return true
    }
}
