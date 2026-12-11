import Foundation

public enum MacHealthRunnerError: LocalizedError {
    case scriptNotFound(String)
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .scriptNotFound(let path):
            return "Could not find mac_health.py at \(path)"
        case .commandFailed(let detail):
            return detail
        }
    }
}

public struct MacHealthRunner: Sendable {
    public let scriptPath: String

    public init(scriptPath: String = (NSHomeDirectory() as NSString).appendingPathComponent(".gemini/config/skills/mac-health/scripts/mac_health.py")) {
        self.scriptPath = scriptPath
    }

    public func runAudit() async throws -> AuditReport {
        try await runAndDecode(["audit"], as: AuditReport.self)
    }

    public func previewCaches() async throws -> CleanupResponse {
        try await runAndDecode(["clean-caches"], as: CleanupResponse.self)
    }

    public func applyCaches() async throws -> CleanupResponse {
        try await runAndDecode(["clean-caches", "--apply"], as: CleanupResponse.self)
    }

    public func previewOrphans() async throws -> CleanupResponse {
        try await runAndDecode(["clean-orphans"], as: CleanupResponse.self)
    }

    public func applyOrphans(targets: [String]) async throws -> CleanupResponse {
        try await runAndDecode(["clean-orphans", "--apply", "--targets"] + targets, as: CleanupResponse.self)
    }

    public func previewSnapshots() async throws -> SnapshotResponse {
        try await runAndDecode(["prune-snapshots"], as: SnapshotResponse.self)
    }

    public func applySnapshots() async throws -> SnapshotResponse {
        try await runAndDecode(["prune-snapshots", "--apply"], as: SnapshotResponse.self)
    }

    public func emptyTrash() async throws -> TrashResponse {
        try await runAndDecode(["empty-trash"], as: TrashResponse.self)
    }

    public func deleteDownloads(_ paths: [String]) async throws {
        let fm = FileManager.default
        for path in paths {
            let url = URL(fileURLWithPath: path)
            try fm.trashItem(at: url, resultingItemURL: nil)
        }
    }

    private func runAndDecode<T: Decodable>(_ args: [String], as type: T.Type) async throws -> T {
        guard FileManager.default.fileExists(atPath: scriptPath) else {
            throw MacHealthRunnerError.scriptNotFound(scriptPath)
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                process.arguments = [scriptPath] + args

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                do {
                    try process.run()
                    let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()

                    if process.terminationStatus != 0 {
                        let errMsg = String(data: errData, encoding: .utf8) ?? "Exit code \(process.terminationStatus)"
                        continuation.resume(throwing: MacHealthRunnerError.commandFailed(errMsg.trimmingCharacters(in: .whitespacesAndNewlines)))
                        return
                    }

                    let decoded = try JSONDecoder().decode(T.self, from: outData)
                    continuation.resume(returning: decoded)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
