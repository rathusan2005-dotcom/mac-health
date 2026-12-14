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
    private(set) var stagedPaths: Set<String> = []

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
        stagedPaths.contains(Self.normalizedPath(url.path))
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
        syncStagedPaths()
    }

    @discardableResult
    func stageByPath(_ path: String) -> String? {
        let expanded = (path as NSString).expandingTildeInPath
        let targetURL = URL(fileURLWithPath: expanded).standardizedFileURL
        let targetPath = Self.normalizedPath(targetURL.path)

        if let match = findNodeQuickly(path: targetPath) {
            if match.isProtected {
                let msg = "Protected Vault: \(match.protectionReason ?? match.name) cannot be staged."
                errorMessage = msg
                return msg
            }
            stage(match)
            return nil
        }
        // Fallback for Guided Actions pointing to a path outside the currently scanned Space Map root
        let vaultGuard = ProtectedVaultGuard()
        if let match = vaultGuard.protectionMatch(for: targetURL) ?? vaultGuard.containsProtectedDescendant(in: targetURL) {
            let msg = "Protected Vault: \(match.reason) cannot be staged."
            errorMessage = msg
            return msg
        }
        guard FileManager.default.fileExists(atPath: targetPath) else {
            let msg = "Path no longer exists: \(targetURL.lastPathComponent)"
            errorMessage = msg
            return msg
        }
        let vals = try? targetURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileSizeKey])
        let isDir = vals?.isDirectory ?? false
        let isPkg = vals?.isPackage ?? false
        let initialSize = isDir ? Int64(0) : Int64(vals?.totalFileAllocatedSize ?? vals?.fileSize ?? 0)
        let node = DiskNode(
            name: targetURL.lastPathComponent,
            url: targetURL,
            sizeBytes: initialSize,
            isDirectory: isDir,
            isPackage: isPkg,
            isProtected: false,
            protectionReason: nil,
            fileCount: 1,
            children: []
        )
        stage(node)

        if isDir {
            Task.detached(priority: .utility) {
                let measured = Self.measureDirectorySize(at: targetURL)
                await MainActor.run { [weak self] in
                    guard let self,
                          let idx = self.stagedNodes.firstIndex(where: { Self.normalizedPath($0.url.path) == targetPath })
                    else { return }
                    let current = self.stagedNodes[idx]
                    self.stagedNodes[idx] = DiskNode(
                        name: current.name,
                        url: current.url,
                        sizeBytes: measured,
                        isDirectory: current.isDirectory,
                        isPackage: current.isPackage,
                        isProtected: current.isProtected,
                        protectionReason: current.protectionReason,
                        fileCount: current.fileCount,
                        children: current.children
                    )
                    self.syncStagedPaths()
                }
            }
        }
        return nil
    }

    private nonisolated static func measureDirectorySize(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: []
        ) else { return 0 }
        var total: Int64 = 0
        for case let item as URL in enumerator {
            guard let vals = try? item.resourceValues(forKeys: keys) else { continue }
            if vals.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if vals.isDirectory != true {
                total += Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
            }
        }
        return total
    }

    func unstage(_ id: URL) {
        let target = Self.normalizedPath(id.path)
        stagedNodes.removeAll { Self.normalizedPath($0.url.path) == target }
        syncStagedPaths()
    }

    func clearStaged() {
        stagedNodes.removeAll()
        syncStagedPaths()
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
            syncStagedPaths()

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

    private func syncStagedPaths() {
        stagedPaths = Set(stagedNodes.map { Self.normalizedPath($0.url.path) })
    }

    private func findNodeQuickly(path targetPath: String) -> DiskNode? {
        if let current = currentNode {
            if Self.normalizedPath(current.url.path) == targetPath {
                return current
            }
            for child in current.children {
                if Self.normalizedPath(child.url.path) == targetPath {
                    return child
                }
                for grandChild in child.children where Self.normalizedPath(grandChild.url.path) == targetPath {
                    return grandChild
                }
            }
        }
        guard let root = rootNode else { return nil }
        return findNode(path: targetPath, in: root)
    }

    private func findNode(path targetPath: String, in node: DiskNode) -> DiskNode? {
        let nodePath = Self.normalizedPath(node.url.path)
        if nodePath == targetPath {
            return node
        }
        guard node.isDirectory, !node.children.isEmpty else {
            return nil
        }
        if nodePath != "/", !targetPath.hasPrefix(nodePath + "/") {
            return nil
        }
        for child in node.children {
            if let found = findNode(path: targetPath, in: child) {
                return found
            }
        }
        return nil
    }

    private nonisolated static func normalizedPath(_ path: String) -> String {
        if path.count > 1, path.hasSuffix("/") {
            return String(path.dropLast())
        }
        return path
    }

    private static func isAncestor(_ ancestor: [String], of descendant: [String]) -> Bool {
        guard descendant.count > ancestor.count else { return false }
        for idx in 0..<ancestor.count {
            if ancestor[idx] != descendant[idx] { return false }
        }
        return true
    }
}
