import Foundation

public struct ForensicDossier: Sendable, Equatable {
    public let path: String
    public let name: String
    public let isProtectedVault: Bool
    public let protectionReason: String?
    public let sizeHuman: String
    public let isDirectory: Bool
    public let isPackage: Bool
    public let lastUsedDate: Date?
    public let modifiedDate: Date?
    public let ecosystemHint: String?
    public let manifestClues: [String]
    public let matchingInstalledApps: [String]
    public let matchingLaunchAgents: [String]
    public let childSummary: [String]

    public func formattedForPrompt() -> String {
        if isProtectedVault {
            return """
            Target: \(path)
            Status: PROTECTED VAULT (\(protectionReason ?? "Hard-locked")). Do NOT recommend staging, trashing, or modifying this path.
            """
        }

        var lines: [String] = [
            "Target Path: \(path)",
            "Type: \(isPackage ? "macOS App/Bundle" : (isDirectory ? "Directory" : "File")) · Size: \(sizeHuman)",
        ]
        let df = ISO8601DateFormatter()
        if let lastUsedDate {
            lines.append("Spotlight Last Used: \(df.string(from: lastUsedDate))")
        }
        if let modifiedDate {
            lines.append("Last Modified: \(df.string(from: modifiedDate))")
        }
        if let ecosystemHint {
            lines.append("Ecosystem Recognition: \(ecosystemHint)")
        }
        if !manifestClues.isEmpty {
            lines.append("Manifest Clues: \(manifestClues.joined(separator: " | "))")
        }
        if !matchingInstalledApps.isEmpty {
            lines.append("Matching Installed Apps: \(matchingInstalledApps.joined(separator: ", "))")
        } else {
            lines.append("Matching Installed Apps: None detected by name/bundle")
        }
        if !matchingLaunchAgents.isEmpty {
            lines.append("Related LaunchAgents/Daemons: \(matchingLaunchAgents.joined(separator: ", "))")
        }
        if !childSummary.isEmpty {
            lines.append("Structure Preview (up to 3 levels, non-vault only):")
            lines.append(contentsOf: childSummary.map { "  - \($0)" })
        }
        return lines.joined(separator: "\n")
    }
}

public struct PathDetective: Sendable {
    public let vaultGuard: ProtectedVaultGuard
    private let applicationsDirectories: [URL]
    private let launchAgentDirectories: [URL]

    public init(
        vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard(),
        applicationsDirectories: [URL]? = nil,
        launchAgentDirectories: [URL]? = nil
    ) {
        self.vaultGuard = vaultGuard
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.applicationsDirectories = applicationsDirectories ?? [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true),
        ]
        self.launchAgentDirectories = launchAgentDirectories ?? [
            home.appendingPathComponent("Library/LaunchAgents", isDirectory: true),
            URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true),
            URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true),
        ]
    }

    public func inspect(url: URL, knownSizeBytes: Int64? = nil) -> ForensicDossier {
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL

        // Hard Vault gate: refuse direct vault paths AND folders containing vault items
        if let match = vaultGuard.protectionMatch(for: url)
            ?? vaultGuard.protectionMatch(for: canonical)
            ?? vaultGuard.containsProtectedDescendant(in: canonical)
        {
            return ForensicDossier(
                path: url.path,
                name: url.lastPathComponent,
                isProtectedVault: true,
                protectionReason: match.reason,
                sizeHuman: knownSizeBytes.map { DiskNode.formatBytes($0) } ?? "—",
                isDirectory: true,
                isPackage: false,
                lastUsedDate: nil,
                modifiedDate: nil,
                ecosystemHint: nil,
                manifestClues: [],
                matchingInstalledApps: [],
                matchingLaunchAgents: [],
                childSummary: []
            )
        }

        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isPackageKey,
            .totalFileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey,
        ]
        let vals = try? canonical.resourceValues(forKeys: keys)
        let isDir = vals?.isDirectory ?? false
        let isPkg = vals?.isPackage ?? false
        let sizeBytes: Int64 = {
            if let knownSizeBytes { return knownSizeBytes }
            if isDir { return computeDirectorySize(at: canonical) }
            return Int64(vals?.totalFileAllocatedSize ?? vals?.fileSize ?? 0)
        }()
        let lastUsed = DustyItemScanner.spotlightLastUsedDate(for: canonical)
        let modified = vals?.contentModificationDate

        let ecosystem = Self.recognizeEcosystem(path: canonical.path)
        let manifests = extractManifestClues(at: canonical, isDirectory: isDir)
        let searchTokens = buildSearchTokens(url: canonical, manifestClues: manifests)
        let matchedApps = findMatchingApps(tokens: searchTokens)
        let matchedAgents = findMatchingLaunchAgents(tokens: searchTokens)
        let treePreview = isDir ? buildChildPreview(at: canonical, maxDepth: 3, maxEntries: 24) : []

        return ForensicDossier(
            path: url.path,
            name: url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent,
            isProtectedVault: false,
            protectionReason: nil,
            sizeHuman: DiskNode.formatBytes(sizeBytes),
            isDirectory: isDir,
            isPackage: isPkg,
            lastUsedDate: lastUsed,
            modifiedDate: modified,
            ecosystemHint: ecosystem,
            manifestClues: manifests,
            matchingInstalledApps: matchedApps,
            matchingLaunchAgents: matchedAgents,
            childSummary: treePreview
        )
    }

    private func extractManifestClues(at url: URL, isDirectory: Bool) -> [String] {
        guard isDirectory else { return [] }
        var clues: [String] = []

        // Check Info.plist (bundle root or Contents/Info.plist)
        let plistCandidates = [
            url.appendingPathComponent("Info.plist"),
            url.appendingPathComponent("Contents/Info.plist"),
        ]
        for plistURL in plistCandidates where FileManager.default.fileExists(atPath: plistURL.path) {
            if vaultGuard.isProtected(plistURL) { continue }
            if let vals = try? plistURL.resourceValues(forKeys: [.isSymbolicLinkKey, .fileSizeKey]),
               vals.isSymbolicLink == true || (vals.fileSize ?? 0) > 131_072
            {
                continue
            }
            if let data = try? Data(contentsOf: plistURL),
               let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            {
                let bundleID = dict["CFBundleIdentifier"] as? String
                let name = (dict["CFBundleDisplayName"] as? String) ?? (dict["CFBundleName"] as? String)
                let version = dict["CFBundleShortVersionString"] as? String
                let parts = [
                    name.map { "AppName=\($0)" },
                    bundleID.map { "BundleID=\($0)" },
                    version.map { "Version=\($0)" },
                ].compactMap { $0 }
                if !parts.isEmpty {
                    clues.append("Info.plist: \(parts.joined(separator: ", "))")
                    break
                }
            }
        }

        // Check package.json
        let pkgJSON = url.appendingPathComponent("package.json")
        if FileManager.default.fileExists(atPath: pkgJSON.path),
           !vaultGuard.isProtected(pkgJSON),
           (try? pkgJSON.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true,
           let data = try? Data(contentsOf: pkgJSON),
           data.count <= 65_536,
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            let name = obj["name"] as? String
            let version = obj["version"] as? String
            let parts = [
                name.map { "name=\($0)" },
                version.map { "version=\($0)" },
            ].compactMap { $0 }
            if !parts.isEmpty {
                clues.append("package.json: \(parts.joined(separator: ", "))")
            }
        }

        return clues
    }

    private func computeDirectorySize(at directory: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: []
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let item as URL in enumerator {
            if vaultGuard.isProtected(item) {
                enumerator.skipDescendants()
                continue
            }
            guard let vals = try? item.resourceValues(forKeys: keys) else { continue }
            if vals.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if vals.isDirectory != true {
                total += Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
            }
        }
        return total
    }

    private func buildChildPreview(at root: URL, maxDepth: Int, maxEntries: Int) -> [String] {
        var lines: [String] = []

        func walk(_ dir: URL, depth: Int, prefix: String) {
            guard depth < maxDepth, lines.count < maxEntries else { return }
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                options: []
            ) else { return }

            let sorted = items.sorted { a, b in
                let sa = (try? a.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]))
                let sb = (try? b.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]))
                let ba = sa?.totalFileAllocatedSize ?? sa?.fileSize ?? 0
                let bb = sb?.totalFileAllocatedSize ?? sb?.fileSize ?? 0
                return ba > bb
            }

            for item in sorted.prefix(8) {
                guard lines.count < maxEntries else { break }
                if vaultGuard.isProtected(item) { continue }
                guard let vals = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileSizeKey]) else { continue }
                if vals.isSymbolicLink == true { continue }

                let rel = prefix.isEmpty ? item.lastPathComponent : "\(prefix)/\(item.lastPathComponent)"
                let isDir = vals.isDirectory ?? false
                let isPkg = vals.isPackage ?? false
                if isDir {
                    lines.append("\(rel)/\(isPkg ? " [bundle]" : "")")
                    if !isPkg {
                        walk(item, depth: depth + 1, prefix: rel)
                    }
                } else {
                    let bytes = Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
                    lines.append("\(rel) (\(DiskNode.formatBytes(bytes)))")
                }
            }
        }

        walk(root, depth: 0, prefix: "")
        return lines
    }

    private func buildSearchTokens(url: URL, manifestClues: [String]) -> [String] {
        let base = url.deletingPathExtension().lastPathComponent.lowercased()
        var tokens: Set<String> = []
        if base.count >= 3 {
            tokens.insert(base)
            for part in base.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) where part.count >= 4 {
                let s = String(part)
                if !["com", "org", "net", "app", "apple", "library", "cache", "caches", "store", "data", "support"].contains(s) {
                    tokens.insert(s)
                }
            }
        }
        for clue in manifestClues {
            for part in clue.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) where part.count >= 4 {
                let s = String(part)
                if !["infopist", "plist", "appname", "bundleid", "version", "package", "json", "name", "com", "org"].contains(s) {
                    tokens.insert(s)
                }
            }
        }
        return Array(tokens)
    }

    private func findMatchingApps(tokens: [String]) -> [String] {
        guard !tokens.isEmpty else { return [] }
        var matches: Set<String> = []
        for dir in applicationsDirectories {
            guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for item in items where item.pathExtension.lowercased() == "app" {
                let low = item.deletingPathExtension().lastPathComponent.lowercased()
                if tokens.contains(where: { low.contains($0) || $0.contains(low) }) {
                    matches.insert(item.lastPathComponent)
                }
            }
        }
        return matches.sorted()
    }

    private func findMatchingLaunchAgents(tokens: [String]) -> [String] {
        guard !tokens.isEmpty else { return [] }
        var matches: Set<String> = []
        for dir in launchAgentDirectories {
            guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for item in items where item.pathExtension.lowercased() == "plist" {
                let low = item.lastPathComponent.lowercased()
                if low.contains("blockadobe") { continue } // never expose Adobe Shield daemon
                if tokens.contains(where: { low.contains($0) }) {
                    matches.insert(item.lastPathComponent)
                }
            }
        }
        return matches.sorted()
    }

    private static func recognizeEcosystem(path: String) -> String? {
        let low = path.lowercased()
        let hints: [(String, String)] = [
            ("/library/pnpm/store", "pnpm global content-addressable package store (safe cache; `pnpm store prune` cleans unreferenced packages)."),
            ("/.npm", "npm global cache directory (safe to clean with `npm cache clean --force`)."),
            ("/caches/yarn", "Yarn package cache (safe to clean with `yarn cache clean`)."),
            ("/caches/homebrew", "Homebrew download cache (safe to clean with `brew cleanup`)."),
            ("/opt/homebrew", "Homebrew installation prefix (installed CLI tools & formulas; use `brew cleanup` rather than deleting folders manually)."),
            ("/developer/xcode/deriveddata", "Xcode DerivedData build artifacts (100% regeneratable)."),
            ("/developer/coresimulator", "Xcode iOS Simulator runtimes & devices (`xcrun simctl delete unavailable` cleans unused simulators)."),
            ("/caches/pip", "Python pip wheel/download cache (`pip cache purge`)."),
            ("/caches/uv", "Python uv package cache (`uv cache clean`)."),
            ("/.cargo/registry", "Rust Cargo crate cache (regeneratable on next `cargo build`)."),
            ("/.gradle/caches", "Gradle build & dependency cache (regeneratable)."),
            ("/caches/cocoapods", "CocoaPods download cache (regeneratable)."),
            ("/containers/com.docker.docker", "Docker Desktop VM disk image (`docker system prune` reclaims unused images/containers)."),
        ]
        for (needle, hint) in hints where low.contains(needle) {
            return hint
        }
        return nil
    }
}
