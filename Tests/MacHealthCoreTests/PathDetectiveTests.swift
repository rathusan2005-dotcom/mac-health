import Foundation
import Testing
@testable import MacHealthCore

@Test func pathDetectiveRefusesProtectedVaultAndExtractsForensicManifestClues() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-detective-\(UUID().uuidString)", isDirectory: true)
    let messagesDir = root.appendingPathComponent("Library/Messages", isDirectory: true)
    let pnpmStore = root.appendingPathComponent("Library/pnpm/store/v11", isDirectory: true)
    let mysteryFolder = root.appendingPathComponent("Library/Application Support/MysteryTool", isDirectory: true)
    let appsDir = root.appendingPathComponent("Applications", isDirectory: true)
    try FileManager.default.createDirectory(at: messagesDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: pnpmStore, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: mysteryFolder, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: appsDir.appendingPathComponent("MysteryTool.app"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    try "secret".write(to: messagesDir.appendingPathComponent("chat.db"), atomically: true, encoding: .utf8)
    try Data(repeating: 0x01, count: 4096).write(to: pnpmStore.appendingPathComponent("pkg.bin"))
    try """
    {"name": "mystery-helper", "version": "1.2.0"}
    """.write(to: mysteryFolder.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)

    let linkToMessages = root.appendingPathComponent("Downloads-link")
    try FileManager.default.createSymbolicLink(at: linkToMessages, withDestinationURL: messagesDir)

    let detective = PathDetective(
        vaultGuard: ProtectedVaultGuard(homeDirectory: root),
        applicationsDirectories: [appsDir],
        launchAgentDirectories: []
    )

    // Review Focus #2: Protected Vault & symlink to Vault must be strictly refused without leaking children
    let vaultDossier = detective.inspect(url: messagesDir)
    #expect(vaultDossier.isProtectedVault)
    #expect(vaultDossier.childSummary.isEmpty)
    #expect(vaultDossier.manifestClues.isEmpty)

    let linkDossier = detective.inspect(url: linkToMessages)
    #expect(linkDossier.isProtectedVault)

    // Ecosystem recognition for pnpm store
    let pnpmDossier = detective.inspect(url: pnpmStore)
    #expect(!pnpmDossier.isProtectedVault)
    #expect(pnpmDossier.ecosystemHint?.lowercased().contains("pnpm") == true)

    // Manifest & installed app matching for mystery folder
    let mysteryDossier = detective.inspect(url: mysteryFolder)
    #expect(!mysteryDossier.isProtectedVault)
    #expect(mysteryDossier.manifestClues.contains { $0.contains("mystery-helper") })
    #expect(mysteryDossier.matchingInstalledApps.contains("MysteryTool.app"))
}
