import Foundation
import Testing
@testable import MacHealthCore

@Test func dustyScannerFindsUnusedAppsAndSmallStaleDownloadsWithoutSizeFloorAndSkipsVault() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-dusty-\(UUID().uuidString)", isDirectory: true)
    let appsDir = root.appendingPathComponent("Applications", isDirectory: true)
    let downloadsDir = root.appendingPathComponent("Downloads", isDirectory: true)
    let oldApp = appsDir.appendingPathComponent("OldApp.app/Contents/MacOS", isDirectory: true)
    let shieldedApp = appsDir.appendingPathComponent("ShieldedApp.app/Contents/Resources", isDirectory: true)
    let freshApp = appsDir.appendingPathComponent("FreshApp.app/Contents/MacOS", isDirectory: true)
    try FileManager.default.createDirectory(at: oldApp, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: shieldedApp, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: freshApp, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    try Data(repeating: 1, count: 16384).write(to: oldApp.appendingPathComponent("OldApp"))
    try "#!/bin/sh\n".write(to: shieldedApp.appendingPathComponent("DT.BlockAdobe.sh"), atomically: true, encoding: .utf8)
    try Data(repeating: 2, count: 8192).write(to: freshApp.appendingPathComponent("FreshApp"))

    // Small stale download (only 512 bytes — must still be included since there is NO 100MB floor!)
    let smallOldDownload = downloadsDir.appendingPathComponent("tiny-old-notes.pdf")
    let freshDownload = downloadsDir.appendingPathComponent("fresh.zip")
    let shieldedFile = downloadsDir.appendingPathComponent("DT.BlockAdobe.sh")
    try Data(repeating: 3, count: 512).write(to: smallOldDownload)
    try Data(repeating: 4, count: 4096).write(to: freshDownload)
    try "#!/bin/sh\n".write(to: shieldedFile, atomically: true, encoding: .utf8)

    let now = Date()
    let daysAgo120 = now.addingTimeInterval(-120 * 86400)
    let daysAgo45 = now.addingTimeInterval(-45 * 86400)
    let daysAgo5 = now.addingTimeInterval(-5 * 86400)

    let fakeDates: [String: Date] = [
        appsDir.appendingPathComponent("OldApp.app").standardizedFileURL.path: daysAgo120,
        appsDir.appendingPathComponent("ShieldedApp.app").standardizedFileURL.path: daysAgo120,
        appsDir.appendingPathComponent("FreshApp.app").standardizedFileURL.path: daysAgo5,
        smallOldDownload.standardizedFileURL.path: daysAgo45,
        freshDownload.standardizedFileURL.path: daysAgo5,
        shieldedFile.standardizedFileURL.path: daysAgo120,
    ]

    let scanner = DustyItemScanner(
        vaultGuard: ProtectedVaultGuard(homeDirectory: root),
        lastUsedDateProvider: { url in fakeDates[url.standardizedFileURL.path] }
    )

    let report = scanner.scan(
        applicationsDirectory: appsDir,
        downloadsDirectory: downloadsDir,
        appThresholdDays: 90,
        downloadThresholdDays: 30,
        now: now
    )

    #expect(report.unusedApps.map(\.name) == ["OldApp.app"])
    #expect(report.unusedApps.first?.sizeBytes ?? 0 >= 16384)
    #expect(report.staleDownloads.map(\.name) == ["tiny-old-notes.pdf"])
    #expect(!report.staleDownloads.contains { $0.name == "DT.BlockAdobe.sh" })
}
