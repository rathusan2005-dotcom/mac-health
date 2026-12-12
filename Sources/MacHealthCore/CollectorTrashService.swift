import Foundation

public struct TrashFailure: Sendable, Equatable {
    public let url: URL
    public let message: String

    public init(url: URL, message: String) {
        self.url = url
        self.message = message
    }
}

public struct TrashResult: Sendable, Equatable {
    public let trashedURLs: [URL]
    public let reclaimedBytes: Int64
    public let failures: [TrashFailure]

    public init(trashedURLs: [URL], reclaimedBytes: Int64, failures: [TrashFailure]) {
        self.trashedURLs = trashedURLs
        self.reclaimedBytes = reclaimedBytes
        self.failures = failures
    }
}

public struct CollectorTrashService: Sendable {
    public let vaultGuard: ProtectedVaultGuard
    private let trashHandler: @Sendable (URL) throws -> Void
    private let adminTrashHandler: @Sendable (URL) throws -> Void

    public init(
        vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard(),
        trashHandler: (@Sendable (URL) throws -> Void)? = nil,
        adminTrashHandler: (@Sendable (URL) throws -> Void)? = nil
    ) {
        self.vaultGuard = vaultGuard
        self.trashHandler = trashHandler ?? { try Self.defaultTrashItem($0) }
        self.adminTrashHandler = adminTrashHandler ?? { try Self.defaultFinderAdminTrash($0) }
    }

    public func trash(nodes: [DiskNode]) async -> TrashResult {
        await Task.detached(priority: .userInitiated) {
            var trashed: [URL] = []
            var reclaimed: Int64 = 0
            var failures: [TrashFailure] = []

            for node in nodes {
                if let match = vaultGuard.containsProtectedDescendant(in: node.url) {
                    failures.append(
                        TrashFailure(
                            url: node.url,
                            message: "Blocked by Protected Vault: \(match.reason)"
                        )
                    )
                    continue
                }

                do {
                    try trashHandler(node.url)
                    trashed.append(node.url)
                    reclaimed += node.sizeBytes
                } catch {
                    if Self.isPermissionError(error) {
                        do {
                            try adminTrashHandler(node.url)
                            trashed.append(node.url)
                            reclaimed += node.sizeBytes
                        } catch let adminError {
                            failures.append(
                                TrashFailure(
                                    url: node.url,
                                    message: adminError.localizedDescription
                                )
                            )
                        }
                    } else {
                        failures.append(
                            TrashFailure(
                                url: node.url,
                                message: error.localizedDescription
                            )
                        )
                    }
                }
            }

            return TrashResult(trashedURLs: trashed, reclaimedBytes: reclaimed, failures: failures)
        }.value
    }

    private static func defaultTrashItem(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    private static func defaultFinderAdminTrash(_ url: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e", "on run argv",
            "-e", "set targetItem to POSIX file (item 1 of argv)",
            "-e", "tell application \"Finder\" to delete targetItem",
            "-e", "end run",
            "--", url.path,
        ]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        try process.run()
        _ = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errText = String(data: errData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Finder failed to move item to Trash."
            if errText.contains("-1743") {
                throw NSError(
                    domain: "MacHealth.CollectorTrash",
                    code: -1743,
                    userInfo: [
                        NSLocalizedDescriptionKey: "Finder Automation permission denied. Allow Mac Health in System Settings → Privacy & Security → Automation → Finder."
                    ]
                )
            }
            if errText.contains("-128") {
                throw NSError(
                    domain: "MacHealth.CollectorTrash",
                    code: -128,
                    userInfo: [NSLocalizedDescriptionKey: "Authentication cancelled."]
                )
            }
            throw NSError(
                domain: "MacHealth.CollectorTrash",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: errText]
            )
        }
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteNoPermissionError {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EACCES) || nsError.code == Int(EPERM)) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isPermissionError(underlying)
        }
        return false
    }
}
