import Foundation

public enum AdvisorMode: String, CaseIterable, Identifiable, Sendable {
    case fast
    case deep

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fast: return "Fast"
        case .deep: return "Deep"
        }
    }

    public var modelID: String {
        switch self {
        case .fast: return "gemini-4-hydrogen-low"
        case .deep: return "gemini-4-neon-medium"
        }
    }
}

public enum CommandSafetyTier: Sendable, Equatable {
    case verifiedSafe
    case reviewCarefully
    case blocked(reason: String)
}

public enum GuidedAction: Identifiable, Sendable, Equatable {
    case stageInCollector(id: UUID = UUID(), label: String, path: String)
    case revealInFinder(id: UUID = UUID(), label: String, path: String)
    case runCommand(id: UUID = UUID(), label: String, command: String, safety: CommandSafetyTier)

    public var id: UUID {
        switch self {
        case .stageInCollector(let id, _, _): return id
        case .revealInFinder(let id, _, _): return id
        case .runCommand(let id, _, _, _): return id
        }
    }

    public var label: String {
        switch self {
        case .stageInCollector(_, let label, _): return label
        case .revealInFinder(_, let label, _): return label
        case .runCommand(_, let label, _, _): return label
        }
    }
}

public struct ParsedAdvisorReply: Sendable, Equatable {
    public let prose: String
    public let actions: [GuidedAction]
    public let droppedCount: Int

    public init(prose: String, actions: [GuidedAction], droppedCount: Int) {
        self.prose = prose
        self.actions = actions
        self.droppedCount = droppedCount
    }
}

public struct ContextPacket: Sendable, Equatable {
    public let systemSummary: String
    public let dustySummary: String
    public let forensicDossier: ForensicDossier?
    public let isDetectiveMode: Bool

    public init(
        systemSummary: String,
        dustySummary: String,
        forensicDossier: ForensicDossier? = nil,
        isDetectiveMode: Bool = false
    ) {
        self.systemSummary = systemSummary
        self.dustySummary = dustySummary
        self.forensicDossier = forensicDossier
        self.isDetectiveMode = isDetectiveMode
    }

    public func renderPrompt(userQuestion: String) -> String {
        var sections: [String] = [
            """
            You are the read-only Mac Health Advisor inside a local macOS app.
            Rules:
            - Be warm, concise, practical, and clear. Never invent file facts not present in the Context Packet.
            - Clearly state a safety verdict (**Safe to Delete**, **Caution**, or **Protected / Keep**) when asked about a file, folder, or app.
            - Protected Vault paths (iMessage, Minecraft/Terraria/GSE Saves, Voice Memos, Adobe Shield) are strictly off-limits.
            - Do NOT run tools or shell commands yourself. Instead, when helpful, propose 1–3 explicit clickable actions inside a single `<guided_actions>` JSON array at the very end of your reply:
              <guided_actions>
              [
                {"type": "run_command", "label": "Prune pnpm store", "command": "pnpm store prune"},
                {"type": "stage_in_collector", "label": "Stage folder in Collector", "path": "/exact/path"},
                {"type": "reveal_in_finder", "label": "Reveal in Finder", "path": "/exact/path"}
              ]
              </guided_actions>
            - Never emit `sudo` commands or actions targeting Protected Vault paths. Omit `<guided_actions>` if no action is appropriate.
            """,
            "### Context Packet (\(isDetectiveMode ? "Detective Mode" : "Fast Mode"))",
        ]

        if !systemSummary.isEmpty {
            sections.append("System Vitals:\n\(systemSummary)")
        }
        if !dustySummary.isEmpty {
            sections.append("Dusty Apps & Stale Downloads:\n\(dustySummary)")
        }
        if let dossier = forensicDossier {
            sections.append("Attached Forensic Dossier:\n\(dossier.formattedForPrompt())")
        }
        sections.append("### User Question\n\(userQuestion)")
        return sections.joined(separator: "\n\n")
    }
}

public struct AdvisorReply: Sendable, Equatable {
    public let conversationID: String?
    public let parsed: ParsedAdvisorReply

    public init(conversationID: String?, parsed: ParsedAdvisorReply) {
        self.conversationID = conversationID
        self.parsed = parsed
    }
}
