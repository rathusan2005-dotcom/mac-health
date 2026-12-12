import Foundation

public struct DiskScanResult: Sendable {
    public let root: DiskNode
    public let skippedCount: Int

    public init(root: DiskNode, skippedCount: Int) {
        self.root = root
        self.skippedCount = skippedCount
    }
}

private final class ScanProgressTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var scannedBytes: Int64 = 0
    private var scannedItems: Int = 0
    private var skippedCount: Int = 0
    private var lastEmit: CFAbsoluteTime = 0
    private let onProgress: (@Sendable (ScanProgress) -> Void)?

    init(onProgress: (@Sendable (ScanProgress) -> Void)?) {
        self.onProgress = onProgress
    }

    func record(bytes: Int64, items: Int = 1, path: String) {
        var payload: ScanProgress?
        lock.lock()
        scannedBytes += bytes
        scannedItems += items
        let now = CFAbsoluteTimeGetCurrent()
        if onProgress != nil, (now - lastEmit) >= 0.12 {
            lastEmit = now
            payload = ScanProgress(
                scannedBytes: scannedBytes,
                scannedItems: scannedItems,
                skippedCount: skippedCount,
                currentPath: path
            )
        }
        lock.unlock()
        if let payload {
            onProgress?(payload)
        }
    }

    func recordSkip() {
        lock.lock()
        skippedCount += 1
        lock.unlock()
    }

    func finalSkippedCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return skippedCount
    }
}

public struct DiskScanner: Sendable {
    public let vaultGuard: ProtectedVaultGuard

    private static let resourceKeys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isPackageKey,
        .totalFileAllocatedSizeKey,
        .fileSizeKey,
    ]

    public init(vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard()) {
        self.vaultGuard = vaultGuard
    }

    public func scan(
        scope: ScanScope,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> DiskScanResult {
        let roots = scope.rootURLs(home: homeDirectory).filter {
            FileManager.default.fileExists(atPath: $0.path)
        }
        guard !roots.isEmpty else {
            let empty = DiskNode(
                name: scope.displayName,
                url: homeDirectory,
                sizeBytes: 0,
                isDirectory: true,
                isPackage: false,
                isProtected: false,
                protectionReason: nil,
                fileCount: 0,
                children: []
            )
            return DiskScanResult(root: empty, skippedCount: 0)
        }

        if roots.count == 1 {
            return try await scanDirectory(roots[0], displayNameOverride: nil, onProgress: onProgress)
        }

        let tracker = ScanProgressTracker(onProgress: onProgress)
        let scannedChildren: [DiskNode] = try await withThrowingTaskGroup(of: DiskNode?.self) { group in
            for url in roots {
                let displayName: String
                if url.standardizedFileURL == homeDirectory.standardizedFileURL {
                    displayName = "Home (\(url.lastPathComponent))"
                } else {
                    displayName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
                }
                group.addTask {
                    try await self.scanNodeParallel(url: url, displayNameOverride: displayName, tracker: tracker)
                }
            }
            var nodes: [DiskNode] = []
            for try await node in group {
                if let node { nodes.append(node) }
            }
            return nodes.sorted { $0.sizeBytes > $1.sizeBytes }
        }

        let totalSize = scannedChildren.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let totalFiles = scannedChildren.reduce(0) { $0 + $1.fileCount }
        let anyProtected = scannedChildren.first { $0.isProtected }

        let composite = DiskNode(
            name: scope.displayName,
            url: URL(fileURLWithPath: "/", isDirectory: true),
            sizeBytes: totalSize,
            isDirectory: true,
            isPackage: false,
            isProtected: anyProtected != nil,
            protectionReason: anyProtected?.protectionReason,
            fileCount: totalFiles,
            children: scannedChildren
        )
        return DiskScanResult(root: composite, skippedCount: tracker.finalSkippedCount())
    }

    public func scanDirectory(
        _ rootURL: URL,
        displayNameOverride: String? = nil,
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> DiskScanResult {
        let tracker = ScanProgressTracker(onProgress: onProgress)
        guard let node = try await scanNodeParallel(
            url: rootURL,
            displayNameOverride: displayNameOverride,
            tracker: tracker
        ) else {
            let fallback = DiskNode(
                name: displayNameOverride ?? rootURL.lastPathComponent,
                url: rootURL,
                sizeBytes: 0,
                isDirectory: true,
                isPackage: false,
                isProtected: vaultGuard.isProtected(rootURL),
                protectionReason: vaultGuard.protectionMatch(for: rootURL)?.reason,
                fileCount: 0,
                children: []
            )
            return DiskScanResult(root: fallback, skippedCount: tracker.finalSkippedCount())
        }
        return DiskScanResult(root: node, skippedCount: tracker.finalSkippedCount())
    }

    private func scanNodeParallel(
        url: URL,
        displayNameOverride: String?,
        tracker: ScanProgressTracker
    ) async throws -> DiskNode? {
        try Task.checkCancellation()
        let fm = FileManager.default
        let childURLs: [URL]
        do {
            childURLs = try fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(Self.resourceKeys),
                options: []
            )
        } catch {
            tracker.recordSkip()
            return nil
        }

        let children: [DiskNode] = try await withThrowingTaskGroup(of: DiskNode?.self) { group in
            for child in childURLs {
                group.addTask {
                    try self.scanNodeSync(url: child, tracker: tracker)
                }
            }
            var collected: [DiskNode] = []
            for try await item in group {
                if let item { collected.append(item) }
            }
            return collected.sorted { $0.sizeBytes > $1.sizeBytes }
        }

        let totalSize = children.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let totalFiles = children.reduce(0) { $0 + $1.fileCount }
        let directMatch = vaultGuard.protectionMatch(for: url)
        let childProtected = children.first { $0.isProtected }
        let reason = directMatch?.reason ?? childProtected?.protectionReason

        return DiskNode(
            name: displayNameOverride ?? (url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent),
            url: url,
            sizeBytes: totalSize,
            isDirectory: true,
            isPackage: false,
            isProtected: directMatch != nil || childProtected != nil,
            protectionReason: reason,
            fileCount: totalFiles,
            children: children
        )
    }

    private func scanNodeSync(url: URL, tracker: ScanProgressTracker) throws -> DiskNode? {
        try Task.checkCancellation()

        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: Self.resourceKeys)
        } catch {
            tracker.recordSkip()
            return nil
        }

        if values.isSymbolicLink == true {
            return nil
        }

        let isDirectory = values.isDirectory ?? false
        let isPackage = values.isPackage ?? false
        let name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        let directMatch = vaultGuard.protectionMatch(for: url)

        if !isDirectory {
            let bytes = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
            tracker.record(bytes: bytes, items: 1, path: url.path)
            return DiskNode(
                name: name,
                url: url,
                sizeBytes: bytes,
                isDirectory: false,
                isPackage: false,
                isProtected: directMatch != nil,
                protectionReason: directMatch?.reason,
                fileCount: 1,
                children: []
            )
        }

        if isPackage {
            let (pkgBytes, pkgFiles, nestedMatch) = try measurePackage(url: url, tracker: tracker)
            let reason = directMatch?.reason ?? nestedMatch?.reason
            return DiskNode(
                name: name,
                url: url,
                sizeBytes: pkgBytes,
                isDirectory: true,
                isPackage: true,
                isProtected: directMatch != nil || nestedMatch != nil,
                protectionReason: reason,
                fileCount: max(1, pkgFiles),
                children: []
            )
        }

        let fm = FileManager.default
        let childURLs: [URL]
        do {
            childURLs = try fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(Self.resourceKeys),
                options: []
            )
        } catch {
            tracker.recordSkip()
            return nil
        }

        var children: [DiskNode] = []
        children.reserveCapacity(childURLs.count)
        var totalSize: Int64 = 0
        var totalFiles = 0
        var inheritedProtectionReason: String?

        for childURL in childURLs {
            if let child = try scanNodeSync(url: childURL, tracker: tracker) {
                children.append(child)
                totalSize += child.sizeBytes
                totalFiles += child.fileCount
                if inheritedProtectionReason == nil, child.isProtected {
                    inheritedProtectionReason = child.protectionReason ?? "Contains Protected Vault"
                }
            }
        }

        children.sort { $0.sizeBytes > $1.sizeBytes }
        let reason = directMatch?.reason ?? inheritedProtectionReason

        return DiskNode(
            name: name,
            url: url,
            sizeBytes: totalSize,
            isDirectory: true,
            isPackage: false,
            isProtected: directMatch != nil || inheritedProtectionReason != nil,
            protectionReason: reason,
            fileCount: totalFiles,
            children: children
        )
    }

    private func measurePackage(
        url: URL,
        tracker: ScanProgressTracker
    ) throws -> (bytes: Int64, files: Int, match: VaultProtectionMatch?) {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(Self.resourceKeys),
            options: [],
            errorHandler: { _, _ in
                tracker.recordSkip()
                return true
            }
        ) else {
            return (0, 0, nil)
        }

        var totalBytes: Int64 = 0
        var fileCount = 0
        var foundMatch: VaultProtectionMatch?

        for case let itemURL as URL in enumerator {
            try Task.checkCancellation()
            guard let vals = try? itemURL.resourceValues(forKeys: Self.resourceKeys) else {
                tracker.recordSkip()
                continue
            }
            if vals.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if foundMatch == nil, let match = vaultGuard.protectionMatch(for: itemURL) {
                foundMatch = match
            }
            if vals.isDirectory != true {
                let bytes = Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
                totalBytes += bytes
                fileCount += 1
            }
        }

        tracker.record(bytes: totalBytes, items: max(1, fileCount), path: url.path)
        return (totalBytes, fileCount, foundMatch)
    }
}
