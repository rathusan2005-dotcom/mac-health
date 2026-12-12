import Foundation
import Testing
@testable import MacHealthCore

@Test func refusesProtectedVaultAndNestedScriptAndFallsBackToAdminOnPermissionError() async throws {
    let tempHome = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-trash-\(UUID().uuidString)", isDirectory: true)
    let safeDir = tempHome.appendingPathComponent("Downloads/old", isDirectory: true)
    let scriptDir = tempHome.appendingPathComponent("Downloads/has-shield", isDirectory: true)
    let adminFile = tempHome.appendingPathComponent("Downloads/root-owned.pkg")
    try FileManager.default.createDirectory(at: safeDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: scriptDir, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 1024).write(to: adminFile)
    try "#!/bin/sh\n".write(to: scriptDir.appendingPathComponent("DT.BlockAdobe.sh"), atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: tempHome) }

    final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        var fast: [URL] = []
        var admin: [URL] = []
        func addFast(_ u: URL) { lock.lock(); fast.append(u); lock.unlock() }
        func addAdmin(_ u: URL) { lock.lock(); admin.append(u); lock.unlock() }
    }
    let rec = Recorder()

    let service = CollectorTrashService(
        vaultGuard: ProtectedVaultGuard(homeDirectory: tempHome),
        trashHandler: { url in
            if url.lastPathComponent == "root-owned.pkg" {
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError)
            }
            rec.addFast(url)
        },
        adminTrashHandler: { url in
            rec.addAdmin(url)
        }
    )

    let nodes = [
        DiskNode(name: "old", url: safeDir, sizeBytes: 500, isDirectory: true, isPackage: false, isProtected: false, protectionReason: nil, fileCount: 1, children: []),
        DiskNode(name: "has-shield", url: scriptDir, sizeBytes: 200, isDirectory: true, isPackage: false, isProtected: false, protectionReason: nil, fileCount: 1, children: []),
        DiskNode(name: "root-owned.pkg", url: adminFile, sizeBytes: 1024, isDirectory: false, isPackage: false, isProtected: false, protectionReason: nil, fileCount: 1, children: []),
    ]

    let result = await service.trash(nodes: nodes)
    #expect(result.trashedURLs.count == 2)
    #expect(result.reclaimedBytes == 1524)
    #expect(result.failures.count == 1)
    #expect(result.failures.first?.url == scriptDir)
    #expect(rec.fast == [safeDir])
    #expect(rec.admin == [adminFile])
}
