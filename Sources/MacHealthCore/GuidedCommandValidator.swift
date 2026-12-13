import Foundation

public struct GuidedCommandValidator: Sendable {
    public let vaultGuard: ProtectedVaultGuard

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

    private static let shellChainTokens: [String] = [
        ";", "&&", "||", "|", "`", "$(", "\n", ">", "<",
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
    }

    public func classify(_ rawCommand: String) -> CommandSafetyTier {
        let trimmed = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .blocked(reason: "Empty command.")
        }

        let lower = trimmed.lowercased()

        // 1. Hard-block privilege escalation
        let tokens = lower.split(whereSeparator: { $0.isWhitespace || $0 == ";" || $0 == "&" || $0 == "|" })
        if tokens.contains("sudo") || tokens.contains("doas") || tokens.contains("su") {
            return .blocked(reason: "Commands using sudo or privilege escalation are blocked.")
        }

        // 2. Hard-block Protected Vault path references
        for forbidden in Self.blockedVaultSubstrings where lower.contains(forbidden) {
            return .blocked(reason: "Command references a Protected Vault path.")
        }

        // 3. Hard-block destructive recursive wipes targeting root or home
        if Self.isDestructiveRootOrHomeRm(lower) {
            return .blocked(reason: "Destructive recursive rm targeting root or Home is blocked.")
        }

        // 4. Hard-block remote pipe-to-shell or disk-level formatters
        if (lower.contains("curl ") || lower.contains("wget ")) && (lower.contains("| sh") || lower.contains("| bash") || lower.contains("| zsh")) {
            return .blocked(reason: "Piping remote downloads into a shell is blocked.")
        }
        if tokens.contains("mkfs") || tokens.contains("diskutil") && lower.contains("erase") || lower.contains("dd if=") {
            return .blocked(reason: "Low-level disk erase commands are blocked.")
        }

        // 5. Never grant Verified Safe if shell chaining / redirection is present
        let hasChaining = Self.shellChainTokens.contains { trimmed.contains($0) }
        if !hasChaining {
            for prefix in Self.verifiedSafePrefixes {
                if lower == prefix || lower.hasPrefix(prefix + " ") {
                    return .verifiedSafe
                }
            }
        }

        return .reviewCarefully
    }

    private static func isDestructiveRootOrHomeRm(_ lower: String) -> Bool {
        guard lower.contains("rm ") else { return false }
        let segments = lower.components(separatedBy: CharacterSet(charactersIn: ";&|\n"))
        for seg in segments {
            let parts = seg.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.first == "rm" else { continue }
            let hasRecursive = parts.contains { $0.hasPrefix("-") && ($0.contains("r") || $0.contains("R")) }
            guard hasRecursive else { continue }
            for arg in parts.dropFirst() where !arg.hasPrefix("-") {
                let clean = arg.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if clean == "/" || clean == "/*" || clean == "~" || clean == "~/" || clean == "~/*" || clean == "$home" || clean == "$home/" || clean == "${home}" {
                    return true
                }
            }
        }
        return false
    }
}

public struct GuidedActionParser: Sendable {
    public let vaultGuard: ProtectedVaultGuard
    public let commandValidator: GuidedCommandValidator

    private struct RawAction: Decodable {
        let type: String
        let label: String
        let path: String?
        let command: String?
    }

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

        guard let openRange = rawReply.range(of: openTag) else {
            return ParsedAdvisorReply(
                prose: rawReply.trimmingCharacters(in: .whitespacesAndNewlines),
                actions: [],
                droppedCount: 0
            )
        }

        let proseBefore = String(rawReply[..<openRange.lowerBound])
        guard let closeRange = rawReply.range(of: closeTag, range: openRange.upperBound..<rawReply.endIndex) else {
            return ParsedAdvisorReply(
                prose: proseBefore.trimmingCharacters(in: .whitespacesAndNewlines),
                actions: [],
                droppedCount: 0
            )
        }

        let jsonSlice = String(rawReply[openRange.upperBound..<closeRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let proseAfter = String(rawReply[closeRange.upperBound...])
        let cleanProse = (proseBefore + "\n" + proseAfter).trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = jsonSlice.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([RawAction].self, from: data)
        else {
            return ParsedAdvisorReply(prose: cleanProse, actions: [], droppedCount: 0)
        }

        var actions: [GuidedAction] = []
        var dropped = 0

        for item in decoded {
            let label = item.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty else {
                dropped += 1
                continue
            }

            switch item.type.lowercased() {
            case "stage_in_collector":
                guard let path = item.path?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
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
                guard let path = item.path?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
                    dropped += 1
                    continue
                }
                let expanded = (path as NSString).expandingTildeInPath
                actions.append(.revealInFinder(label: label, path: expanded))

            case "run_command":
                guard let command = item.command?.trimmingCharacters(in: .whitespacesAndNewlines), !command.isEmpty else {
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

        return ParsedAdvisorReply(prose: cleanProse, actions: actions, droppedCount: dropped)
    }
}
