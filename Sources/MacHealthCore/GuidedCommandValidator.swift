import Foundation

public struct GuidedCommandValidator: Sendable {
    public let vaultGuard: ProtectedVaultGuard
    private let homePathLower: String

    private static let verifiedSafePrefixes: [String] = [
        "pnpm store prune",
        "npm cache clean",
        "yarn cache clean",
        "brew cleanup",
        "brew autoremove",
        "pip cache purge",
        "pip3 cache purge",
        "uv cache clean",
        "uv cache prune",
        "cargo cache",
        "xcrun simctl delete unavailable",
        "docker system prune",
        "docker builder prune",
        "pod cache clean",
    ]

    private static let shellMetacharacters: [String] = [
        ";", "&", "|", "`", "$", "(", ")", "{", "}", "\n", "\r", ">", "<", "\\",
    ]

    private static let blockedVaultSubstrings: [String] = [
        "library/messages",
        "dt.blockadobe",
        "blockadobe",
        "application support/minecraft",
        "application support/terraria",
        "application support/gse saves",
        "com.apple.voicememos",
        "voicememos.shared",
    ]

    public init(vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard()) {
        self.vaultGuard = vaultGuard
        self.homePathLower = vaultGuard.homeDirectory.standardizedFileURL.path.lowercased()
    }

    public func classify(_ rawCommand: String) -> CommandSafetyTier {
        let trimmed = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .blocked(reason: "Empty command.")
        }

        // Normalize quotes & backslash escapes to catch obfuscation like `'sudo'`, `\rm`, `~/Library/'Messages'`
        let dequoted = Self.stripQuotesAndBackslashes(trimmed)
        let lower = dequoted.lowercased()

        // 1. Hard-block privilege escalation anywhere (including /usr/bin/sudo, $(sudo ...), (sudo ...), command sudo)
        let commandWords = Self.extractNormalizedTokens(lower)
        for word in commandWords {
            let base = (word as NSString).lastPathComponent
            if base == "sudo" || base == "doas" || base == "su" {
                return .blocked(reason: "Commands using sudo or privilege escalation are blocked.")
            }
        }

        // 2. Hard-block Protected Vault path references (including quoted/escaped forms)
        for forbidden in Self.blockedVaultSubstrings where lower.contains(forbidden) {
            return .blocked(reason: "Command references a Protected Vault path.")
        }

        // 3. Hard-block destructive recursive rm targeting root, Home, or Protected Vault ancestors
        if isDestructiveOrVaultAncestorRm(lower) {
            return .blocked(reason: "Destructive recursive rm targeting root, Home, or Protected Vault ancestors is blocked.")
        }

        // 4. Hard-block remote pipe-to-shell or disk-level formatters
        if (lower.contains("curl ") || lower.contains("wget ")) && (lower.contains("| sh") || lower.contains("| bash") || lower.contains("| zsh")) {
            return .blocked(reason: "Piping remote downloads into a shell is blocked.")
        }
        if commandWords.contains(where: { ($0 as NSString).lastPathComponent == "mkfs" })
            || (commandWords.contains(where: { ($0 as NSString).lastPathComponent == "diskutil" }) && lower.contains("erase"))
            || lower.contains("dd if=")
        {
            return .blocked(reason: "Low-level disk erase commands are blocked.")
        }

        // 5. Never grant Verified Safe if ANY shell metacharacter / chaining exists or non-whitelisted chars appear
        let hasMeta = Self.shellMetacharacters.contains { trimmed.contains($0) }
        let safeCharset = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ._:/=@+-")
        let isPureSafeChars = trimmed.unicodeScalars.allSatisfy { safeCharset.contains($0) }

        if !hasMeta && isPureSafeChars {
            let trimmedLower = trimmed.lowercased()
            for prefix in Self.verifiedSafePrefixes {
                if trimmedLower == prefix || trimmedLower.hasPrefix(prefix + " ") {
                    return .verifiedSafe
                }
            }
        }

        return .reviewCarefully
    }

    private func isDestructiveOrVaultAncestorRm(_ lower: String) -> Bool {
        let segments = lower.components(separatedBy: CharacterSet(charactersIn: ";&|\n\r()"))
        for seg in segments {
            let parts = seg.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let rmIndex = parts.firstIndex(where: { ($0 as NSString).lastPathComponent == "rm" }) else { continue }
            let afterRm = Array(parts.dropFirst(rmIndex + 1))
            let hasRecursive = afterRm.contains { $0.hasPrefix("-") && ($0.contains("r") || $0 == "--recursive") }
            guard hasRecursive else { continue }

            // Reconstruct space-containing paths (e.g. `~/Library/Application Support`) from non-flag args
            let pathArgs = afterRm.filter { !$0.hasPrefix("-") }
            let joinedArgs = pathArgs.joined(separator: " ")

            for candidate in (pathArgs + [joinedArgs]) {
                let clean = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    .replacingOccurrences(of: "//", with: "/")
                guard !clean.isEmpty else { continue }

                if clean == "/" || clean == "/*" || clean == "/." || clean == "/./"
                    || clean == "~" || clean == "~/" || clean == "~/*"
                    || clean == "$home" || clean == "$home/" || clean == "$home/*"
                    || clean == "${home}" || clean == "${home}/" || clean == "${home}/*"
                    || clean == homePathLower || clean == homePathLower + "/" || clean == homePathLower + "/*"
                {
                    return true
                }

                // Check Protected Vault & Vault ancestors via vaultGuard
                let expandedPath: String
                if clean.hasPrefix("~/") {
                    expandedPath = homePathLower + "/" + clean.dropFirst(2)
                } else if clean.hasPrefix("$home/") {
                    expandedPath = homePathLower + "/" + clean.dropFirst(6)
                } else if clean.hasPrefix("${home}/") {
                    expandedPath = homePathLower + "/" + clean.dropFirst(8)
                } else {
                    expandedPath = clean
                }

                if expandedPath.hasPrefix("/") {
                    let targetURL = URL(fileURLWithPath: expandedPath)
                    if vaultGuard.isProtected(targetURL) || vaultGuard.containsProtectedDescendant(in: targetURL) != nil {
                        return true
                    }
                }
            }
        }
        return false
    }

    private static func stripQuotesAndBackslashes(_ input: String) -> String {
        var out = ""
        out.reserveCapacity(input.count)
        for ch in input where ch != "'" && ch != "\"" && ch != "\\" {
            out.append(ch)
        }
        return out
    }

    private static func extractNormalizedTokens(_ lower: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ";&|`$(){}"))
        return lower.components(separatedBy: separators).filter { !$0.isEmpty }
    }
}

public struct GuidedActionParser: Sendable {
    public let vaultGuard: ProtectedVaultGuard
    public let commandValidator: GuidedCommandValidator

    public init(
        vaultGuard: ProtectedVaultGuard = ProtectedVaultGuard(),
        commandValidator: GuidedCommandValidator = GuidedCommandValidator()
    ) {
        self.vaultGuard = vaultGuard
        self.commandValidator = commandValidator
    }

    public func parse(_ rawReply: String) -> ParsedAdvisorReply {
        let openTag = "<guided_actions>"
        let closeTag = "</guided_actions>"

        var remaining = rawReply
        var proseChunks: [String] = []
        var actions: [GuidedAction] = []
        var dropped = 0

        while let openRange = remaining.range(of: openTag) {
            proseChunks.append(String(remaining[..<openRange.lowerBound]))
            guard let closeRange = remaining.range(of: closeTag, range: openRange.upperBound..<remaining.endIndex) else {
                remaining = ""
                break
            }

            let rawBlock = String(remaining[openRange.upperBound..<closeRange.lowerBound])
            let jsonSlice = Self.stripMarkdownFences(rawBlock)
            parseActionBlock(jsonSlice, into: &actions, dropped: &dropped)
            remaining = String(remaining[closeRange.upperBound...])
        }

        if !remaining.isEmpty {
            proseChunks.append(remaining)
        }

        let cleanProse = proseChunks
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return ParsedAdvisorReply(prose: cleanProse, actions: actions, droppedCount: dropped)
    }

    private func parseActionBlock(_ jsonSlice: String, into actions: inout [GuidedAction], dropped: inout Int) {
        guard let data = jsonSlice.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any]
        else {
            return
        }

        for element in array {
            guard let dict = element as? [String: Any],
                  let type = (dict["type"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  let label = (dict["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !label.isEmpty
            else {
                dropped += 1
                continue
            }

            switch type {
            case "stage_in_collector":
                guard let path = (dict["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      path.hasPrefix("/") || path.hasPrefix("~/")
                else {
                    dropped += 1
                    continue
                }
                let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                if vaultGuard.isProtected(url) || vaultGuard.containsProtectedDescendant(in: url) != nil {
                    dropped += 1
                    continue
                }
                actions.append(.stageInCollector(label: label, path: url.path))

            case "reveal_in_finder":
                guard let path = (dict["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      path.hasPrefix("/") || path.hasPrefix("~/")
                else {
                    dropped += 1
                    continue
                }
                let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                if vaultGuard.isProtected(url) || vaultGuard.containsProtectedDescendant(in: url) != nil {
                    dropped += 1
                    continue
                }
                actions.append(.revealInFinder(label: label, path: url.path))

            case "run_command":
                guard let command = (dict["command"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !command.isEmpty
                else {
                    dropped += 1
                    continue
                }
                let safety = commandValidator.classify(command)
                if case .blocked = safety {
                    dropped += 1
                    continue
                }
                actions.append(.runCommand(label: label, command: command, safety: safety))

            default:
                dropped += 1
            }
        }
    }

    private static func stripMarkdownFences(_ raw: String) -> String {
        var lines = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines)
        if let first = lines.first?.trimmingCharacters(in: .whitespaces), first.hasPrefix("```") {
            lines.removeFirst()
        }
        if let last = lines.last?.trimmingCharacters(in: .whitespaces), last.hasPrefix("```") {
            lines.removeLast()
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
