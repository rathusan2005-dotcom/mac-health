import Foundation
import Testing
@testable import MacHealthCore

@Test func scansHierarchyTreatsPackagesAsOpaqueLeavesSkipsSymlinksAndPropagatesProtection() async throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-scan-\(UUID().uuidString)", isDirectory: true)
    let appsDir = root.appendingPathComponent("Apps", isDirectory: true)
    let appBundle = appsDir.appendingPathComponent("Demo.app", isDirectory: true)
    let appContents = appBundle.appendingPathComponent("Contents/MacOS", isDirectory: true)
    let docsDir = root.appendingPathComponent("Docs", isDirectory: true)
    try FileManager.default.createDirectory(at: appContents, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    // File inside .app bundle (Review Focus #4)
    try Data(repeating: 0xAA, count: 8192).write(to: appContents.appendingPathComponent("Demo"))
    // Regular file + nested DT.BlockAdobe.sh in Docs
    try Data(repeating: 0xBB, count: 4096).write(to: docsDir.appendingPathComponent("big.bin"))
    try "#!/bin/sh\n".write(to: docsDir.appendingPathComponent("DT.BlockAdobe.sh"), atomically: true, encoding: .utf8)
    // Symlink loop back to root (Review Focus #1)
    try FileManager.default.createSymbolicLink(at: docsDir.appendingPathComponent("loop"), withDestinationURL: root)

    let scanner = DiskScanner(vaultGuard: ProtectedVaultGuard(homeDirectory: root))
    let result = try await scanner.scanDirectory(root)

    #expect(result.root.sizeBytes >= 12288)
    let appsNode = try #require(result.root.children.first { $0.name == "Apps" })
    let bundleNode = try #require(appsNode.children.first { $0.name == "Demo.app" })
    #expect(bundleNode.isPackage)
    #expect(bundleNode.children.isEmpty) // opaque leaf
    #expect(bundleNode.sizeBytes >= 8192)

    let docsNode = try #require(result.root.children.first { $0.name == "Docs" })
    #expect(docsNode.isProtected) // propagated bottom-up from DT.BlockAdobe.sh
    #expect(!docsNode.children.contains { $0.name == "loop" }) // symlink skipped
}
