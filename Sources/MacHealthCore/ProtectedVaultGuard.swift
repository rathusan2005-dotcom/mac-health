import Foundation

public struct VaultProtectionMatch: Sendable, Equatable {
    public let reason: String

    public init(reason: String) {
        self.reason = reason
    }
}

public struct ProtectedVaultGuard: Sendable {
    private struct AnchoredVault: Sendable {
        let components: [String]
        let label: String
    }

    public let homeDirectory: URL
    private let anchoredVaults: [AnchoredVault]
    private let launchDaemonsComponents: [String]

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let canonicalHome = Self.canonicalURL(homeDirectory)
        self.homeDirectory = canonicalHome
        let entries: [(String, String)] = [
            ("Library/Messages", "iMessage History"),
            ("Library/Application Support/minecraft", "Game Saves (Minecraft)"),
            ("Library/Application Support/Terraria", "Game Saves (Terraria)"),
            ("Library/Application Support/GSE Saves", "Game Saves (GSE Saves)"),
            ("Library/Application Support/com.apple.voicememos", "Voice Memos"),
            ("Library/Group Containers/group.com.apple.VoiceMemos.shared", "Voice Memos"),
        ]
        self.anchoredVaults = entries.map { relative, label in
            let fullURL = Self.canonicalURL(canonicalHome.appendingPathComponent(relative))
            return AnchoredVault(components: fullURL.pathComponents, label: label)
        }
        self.launchDaemonsComponents = Self.canonicalURL(URL(fileURLWithPath: "/Library/LaunchDaemons")).pathComponents
    }

    public func protectionMatch(for url: URL) -> VaultProtectionMatch? {
        let canonical = Self.canonicalURL(url)
        let components = canonical.pathComponents
        let lastNameLower = canonical.lastPathComponent.lowercased()

        // 1. Exact Adobe Shield script filename anywhere on disk
        if lastNameLower == "dt.blockadobe.sh" {
            return VaultProtectionMatch(reason: "Adobe Shield (DT.BlockAdobe.sh)")
        }

        // 2. Adobe Shield LaunchDaemon plist inside /Library/LaunchDaemons
        if Self.isDescendantOrSame(components, of: launchDaemonsComponents),
           components.count > launchDaemonsComponents.count,
           lastNameLower.contains("blockadobe")
        {
            return VaultProtectionMatch(reason: "Adobe Shield LaunchDaemon")
        }

        // 3. Anchored user vaults (exact match, descendant inside vault, or ancestor containing vault)
        for vault in anchoredVaults {
            if Self.isDescendantOrSame(components, of: vault.components) {
                return VaultProtectionMatch(reason: vault.label)
            }
            if Self.isDescendantOrSame(vault.components, of: components) {
                return VaultProtectionMatch(reason: "Contains Protected Vault (\(vault.label))")
            }
        }

        // 4. Ancestor of /Library/LaunchDaemons (e.g. /Library or /Library/LaunchDaemons)
        if Self.isDescendantOrSame(launchDaemonsComponents, of: components) {
            return VaultProtectionMatch(reason: "Contains System LaunchDaemons (Adobe Shield)")
        }

        return nil
    }

    public func isProtected(_ url: URL) -> Bool {
        protectionMatch(for: url) != nil
    }

    public func containsProtectedDescendant(in directory: URL) -> VaultProtectionMatch? {
        if let direct = protectionMatch(for: directory) {
            return direct
        }
        let canonical = Self.canonicalURL(directory)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: canonical.path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }

        var unreadableEncountered = false
        guard let enumerator = FileManager.default.enumerator(
            at: canonical,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isPackageKey],
            options: [],
            errorHandler: { _, _ in
                unreadableEncountered = true
                return false
            }
        ) else {
            return VaultProtectionMatch(reason: "Unable to inspect directory contents safely")
        }

        for case let itemURL as URL in enumerator {
            if let match = protectionMatch(for: itemURL) {
                return match
            }
        }
        if unreadableEncountered {
            return VaultProtectionMatch(reason: "Contains unreadable subfolder that cannot be verified safe")
        }
        return nil
    }

    private static func canonicalURL(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    private static func isDescendantOrSame(_ candidate: [String], of ancestor: [String]) -> Bool {
        guard candidate.count >= ancestor.count else { return false }
        for idx in 0..<ancestor.count {
            if candidate[idx].caseInsensitiveCompare(ancestor[idx]) != .orderedSame {
                return false
            }
        }
        return true
    }
}
