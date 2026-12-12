import Foundation
import Testing
@testable import MacHealthCore

@Test func protectsExactVaultPathsAndAncestorsButNotUnrelatedSubstrings() throws {
    let fakeHome = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-vault-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: fakeHome) }

    let guardRules = ProtectedVaultGuard(homeDirectory: fakeHome)

    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Messages")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Messages/chat.db")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library"))) // ancestor of Messages
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/minecraft")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/Terraria")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/GSE Saves")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Application Support/com.apple.voicememos")))
    #expect(guardRules.isProtected(fakeHome.appendingPathComponent("Library/Group Containers/group.com.apple.VoiceMemos.shared")))
    #expect(guardRules.isProtected(URL(fileURLWithPath: "/usr/local/bin/DT.BlockAdobe.sh")))
    #expect(guardRules.isProtected(URL(fileURLWithPath: "/Library/LaunchDaemons/com.dt.BlockAdobe.plist")))

    // Unrelated filename containing game-save substring must NOT be locked
    #expect(!guardRules.isProtected(fakeHome.appendingPathComponent("Downloads/minecraft.dmg")))
    #expect(!guardRules.isProtected(fakeHome.appendingPathComponent("Downloads")))
    #expect(!guardRules.isProtected(fakeHome.appendingPathComponent("Library/Caches/Homebrew")))
}

@Test func protectsSymlinkPointingToVaultAndNestedAdobeScript() throws {
    let tempRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-vault-sym-\(UUID().uuidString)", isDirectory: true)
    let messagesDir = tempRoot.appendingPathComponent("Library/Messages", isDirectory: true)
    let downloadsDir = tempRoot.appendingPathComponent("Downloads", isDirectory: true)
    let nestedScriptDir = downloadsDir.appendingPathComponent("scripts", isDirectory: true)
    try FileManager.default.createDirectory(at: messagesDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: nestedScriptDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempRoot) }

    let symlinkURL = downloadsDir.appendingPathComponent("msg-link")
    try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: messagesDir)
    let scriptURL = nestedScriptDir.appendingPathComponent("DT.BlockAdobe.sh")
    try "#!/bin/sh\n".write(to: scriptURL, atomically: true, encoding: .utf8)

    let guardRules = ProtectedVaultGuard(homeDirectory: tempRoot)
    #expect(guardRules.isProtected(symlinkURL))
    #expect(guardRules.containsProtectedDescendant(in: downloadsDir) != nil)
}

@Test func inspectsInsideNestedBundlesAndFailsClosedOnUnreadableSubdirectory() throws {
    let tempRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("mh-vault-bundle-\(UUID().uuidString)", isDirectory: true)
    let parentWithBundle = tempRoot.appendingPathComponent("Downloads/Tools", isDirectory: true)
    let nestedBundle = parentWithBundle.appendingPathComponent("Shield.bundle/Contents", isDirectory: true)
    let parentWithLockedDir = tempRoot.appendingPathComponent("Downloads/LockedParent", isDirectory: true)
    let unreadableDir = parentWithLockedDir.appendingPathComponent("Secret", isDirectory: true)

    try FileManager.default.createDirectory(at: nestedBundle, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: unreadableDir, withIntermediateDirectories: true)
    try "#!/bin/sh\n".write(
        to: nestedBundle.appendingPathComponent("DT.BlockAdobe.sh"),
        atomically: true,
        encoding: .utf8
    )
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unreadableDir.path)
    defer {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: unreadableDir.path)
        try? FileManager.default.removeItem(at: tempRoot)
    }

    let guardRules = ProtectedVaultGuard(homeDirectory: tempRoot)
    #expect(guardRules.containsProtectedDescendant(in: parentWithBundle) != nil)
    #expect(guardRules.containsProtectedDescendant(in: parentWithLockedDir) != nil)
}
