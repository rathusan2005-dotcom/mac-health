import Foundation

public struct DiskNode: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let revision: UUID
    public let name: String
    public let url: URL
    public let sizeBytes: Int64
    public let isDirectory: Bool
    public let isPackage: Bool
    public let isProtected: Bool
    public let protectionReason: String?
    public let fileCount: Int
    public let children: [DiskNode]

    public init(
        name: String,
        url: URL,
        sizeBytes: Int64,
        isDirectory: Bool,
        isPackage: Bool,
        isProtected: Bool,
        protectionReason: String?,
        fileCount: Int,
        children: [DiskNode],
        revision: UUID = UUID()
    ) {
        self.revision = revision
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isProtected = isProtected
        self.protectionReason = protectionReason
        self.fileCount = fileCount
        self.children = children
    }

    public static func == (lhs: DiskNode, rhs: DiskNode) -> Bool {
        lhs.revision == rhs.revision &&
            lhs.url == rhs.url &&
            lhs.sizeBytes == rhs.sizeBytes &&
            lhs.fileCount == rhs.fileCount &&
            lhs.isProtected == rhs.isProtected &&
            lhs.children.count == rhs.children.count
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(revision)
        hasher.combine(url)
    }

    public var sizeHuman: String {
        Self.formatBytes(sizeBytes)
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: max(0, bytes))
    }
}

public enum ScanScope: Hashable, Sendable {
    case keyAreas
    case home
    case applications
    case library
    case custom(URL)

    public var displayName: String {
        switch self {
        case .keyAreas: return "Key Areas"
        case .home: return "Home"
        case .applications: return "Apps"
        case .library: return "Library"
        case .custom(let url): return url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        }
    }

    public func rootURLs(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        switch self {
        case .keyAreas:
            return [
                home,
                URL(fileURLWithPath: "/Applications", isDirectory: true),
                URL(fileURLWithPath: "/Library", isDirectory: true),
            ]
        case .home:
            return [home]
        case .applications:
            return [URL(fileURLWithPath: "/Applications", isDirectory: true)]
        case .library:
            return [URL(fileURLWithPath: "/Library", isDirectory: true)]
        case .custom(let url):
            return [url]
        }
    }
}

public struct ScanProgress: Sendable, Equatable {
    public let scannedBytes: Int64
    public let scannedItems: Int
    public let skippedCount: Int
    public let currentPath: String

    public init(scannedBytes: Int64, scannedItems: Int, skippedCount: Int, currentPath: String) {
        self.scannedBytes = scannedBytes
        self.scannedItems = scannedItems
        self.skippedCount = skippedCount
        self.currentPath = currentPath
    }
}

public enum DiskTreeMutator {
    public static func removing(urls: Set<URL>, from root: DiskNode) -> DiskNode? {
        let normalizedPaths = Set(urls.map { $0.standardizedFileURL.path })
        return prune(node: root, removingPaths: normalizedPaths)
    }

    private static func prune(node: DiskNode, removingPaths targets: Set<String>) -> DiskNode? {
        if targets.contains(node.url.standardizedFileURL.path) {
            return nil
        }
        guard node.isDirectory, !node.isPackage, !node.children.isEmpty else {
            return node
        }

        let surviving = node.children
            .compactMap { prune(node: $0, removingPaths: targets) }
            .sorted { $0.sizeBytes > $1.sizeBytes }

        let totalSize = surviving.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let totalFiles = surviving.reduce(0) { $0 + $1.fileCount }

        return DiskNode(
            name: node.name,
            url: node.url,
            sizeBytes: totalSize,
            isDirectory: node.isDirectory,
            isPackage: node.isPackage,
            isProtected: node.isProtected,
            protectionReason: node.protectionReason,
            fileCount: totalFiles,
            children: surviving
        )
    }
}
