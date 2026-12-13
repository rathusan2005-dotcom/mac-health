import AppKit
import Foundation
import MacHealthCore
import Observation

struct AdvisorMessage: Identifiable, Equatable {
    enum Role: Equatable {
        case user
        case advisor
    }

    let id: UUID
    let role: Role
    let text: String
    let actions: [GuidedAction]
    let usedDetectiveMode: Bool
    let attachedPathName: String?

    init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        actions: [GuidedAction] = [],
        usedDetectiveMode: Bool = false,
        attachedPathName: String? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.actions = actions
        self.usedDetectiveMode = usedDetectiveMode
        self.attachedPathName = attachedPathName
    }
}

struct PendingCommandAction: Identifiable, Equatable {
    let id: UUID
    let label: String
    let command: String
    let safety: CommandSafetyTier
}

@MainActor
@Observable
final class AdvisorViewModel {
    private let provider: AdvisorProvider
    private let detective: PathDetective
    private let commandRunner: GuidedCommandRunner

    private var activeSendTask: Task<Void, Never>?
    private var activeSendID = UUID()
    private var activeCommandTask: Task<Void, Never>?
    private var activeCommandID = UUID()
    private var conversationID: String?

    var isOpen = false
    var mode: AdvisorMode = .fast
    var messages: [AdvisorMessage] = []
    var draftText = ""
    var attachedNode: DiskNode?
    var inputFocusID = UUID()

    var isSending = false
    var isRunningDetective = false
    var streamingText = ""
    var errorMessage: String?
    var statusNotice: String?

    // Command approval sheet state
    var pendingCommand: PendingCommandAction?
    var isRunningCommand = false
    var commandOutput = ""
    var commandResult: CommandExecutionResult?
    var commandError: String?

    init(
        provider: AdvisorProvider = AgyCLIProvider(),
        detective: PathDetective = PathDetective(),
        commandRunner: GuidedCommandRunner = GuidedCommandRunner()
    ) {
        self.provider = provider
        self.detective = detective
        self.commandRunner = commandRunner
    }

    func toggleDrawer() {
        isOpen.toggle()
    }

    func resetChat() {
        activeSendID = UUID()
        activeSendTask?.cancel()
        activeSendTask = nil
        conversationID = nil
        messages = []
        streamingText = ""
        isSending = false
        isRunningDetective = false
        errorMessage = nil
        statusNotice = nil
        attachedNode = nil
    }

    func attach(_ node: DiskNode) {
        attachedNode = node
        isOpen = true
        inputFocusID = UUID()
    }

    func detachNode() {
        attachedNode = nil
    }

    func askAbout(
        node: DiskNode,
        report: AuditReport?,
        dustyReport: DustyReport?
    ) {
        attachedNode = node
        isOpen = true
        let prompt = "What is \"\(node.name)\" (\(node.sizeHuman)), how does it affect my Mac, and is it safe to delete or clean?"
        send(prompt: prompt, report: report, dustyReport: dustyReport, forceDetective: true)
    }

    func sendCurrentDraft(report: AuditReport?, dustyReport: DustyReport?) {
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }
        draftText = ""
        send(prompt: trimmed, report: report, dustyReport: dustyReport, forceDetective: false)
    }

    func send(
        prompt: String,
        report: AuditReport?,
        dustyReport: DustyReport?,
        forceDetective: Bool = false
    ) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        activeSendTask?.cancel()
        let sendID = UUID()
        activeSendID = sendID
        errorMessage = nil
        statusNotice = nil
        streamingText = ""
        isRunningDetective = false
        isSending = true

        let targetNode = attachedNode
        let extractedPathURL = targetNode?.url ?? Self.extractPathURL(from: trimmed)
        let shouldUseDetective = forceDetective || mode == .deep || extractedPathURL != nil
        let effectiveMode: AdvisorMode = (forceDetective && mode == .fast) ? .fast : mode

        messages.append(
            AdvisorMessage(
                role: .user,
                text: trimmed,
                usedDetectiveMode: shouldUseDetective,
                attachedPathName: targetNode?.name ?? extractedPathURL?.lastPathComponent
            )
        )

        let systemSummary = Self.buildSystemSummary(report: report)
        let dustySummary = Self.buildDustySummary(dustyReport: dustyReport)
        let currentConversationID = conversationID
        let detectiveRef = detective
        let providerRef = provider

        activeSendTask = Task {
            var dossier: ForensicDossier? = nil
            if shouldUseDetective, let inspectURL = extractedPathURL {
                self.isRunningDetective = true
                let knownBytes = targetNode?.sizeBytes
                dossier = await Task.detached(priority: .userInitiated) {
                    detectiveRef.inspect(url: inspectURL, knownSizeBytes: knownBytes)
                }.value
                guard !Task.isCancelled, self.activeSendID == sendID else { return }
                self.isRunningDetective = false
            }

            let packet = ContextPacket(
                systemSummary: systemSummary,
                dustySummary: dustySummary,
                forensicDossier: dossier,
                isDetectiveMode: shouldUseDetective
            )

            do {
                let reply = try await providerRef.send(
                    prompt: trimmed,
                    context: packet,
                    mode: effectiveMode,
                    conversationID: currentConversationID
                ) { [weak self] delta in
                    Task { @MainActor in
                        guard let self, self.isSending, self.activeSendID == sendID else { return }
                        self.streamingText += delta
                    }
                }
                guard !Task.isCancelled, self.activeSendID == sendID else { return }
                self.activeSendID = UUID()
                self.conversationID = reply.conversationID ?? self.conversationID
                self.streamingText = ""
                self.isSending = false
                self.messages.append(
                    AdvisorMessage(
                        role: .advisor,
                        text: reply.parsed.prose,
                        actions: reply.parsed.actions,
                        usedDetectiveMode: shouldUseDetective
                    )
                )
            } catch is CancellationError {
                guard self.activeSendID == sendID else { return }
                self.isSending = false
                self.isRunningDetective = false
                self.streamingText = ""
            } catch {
                guard self.activeSendID == sendID else { return }
                self.isSending = false
                self.isRunningDetective = false
                self.streamingText = ""
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func cancelSending() {
        activeSendID = UUID()
        activeSendTask?.cancel()
        activeSendTask = nil
        isSending = false
        isRunningDetective = false
        streamingText = ""
    }

    func openCommandApproval(label: String, command: String, safety: CommandSafetyTier) {
        commandOutput = ""
        commandResult = nil
        commandError = nil
        isRunningCommand = false
        pendingCommand = PendingCommandAction(id: UUID(), label: label, command: command, safety: safety)
    }

    func runPendingCommand(onSuccess: (@MainActor () -> Void)? = nil) {
        guard let pending = pendingCommand, !isRunningCommand else { return }
        activeCommandTask?.cancel()
        let cmdID = UUID()
        activeCommandID = cmdID
        isRunningCommand = true
        commandOutput = ""
        commandResult = nil
        commandError = nil

        let runner = commandRunner
        activeCommandTask = Task {
            do {
                let result = try await runner.run(command: pending.command) { [weak self] chunk in
                    Task { @MainActor in
                        guard let self, self.isRunningCommand, self.activeCommandID == cmdID else { return }
                        self.commandOutput += chunk
                    }
                }
                guard !Task.isCancelled, self.activeCommandID == cmdID else { return }
                self.activeCommandID = UUID()
                self.commandResult = result
                self.isRunningCommand = false
                if result.succeeded {
                    self.statusNotice = "Completed: \(pending.label)"
                    onSuccess?()
                }
            } catch is CancellationError {
                guard self.activeCommandID == cmdID else { return }
                self.isRunningCommand = false
                self.commandError = "Command cancelled."
            } catch {
                guard self.activeCommandID == cmdID else { return }
                self.isRunningCommand = false
                self.commandError = error.localizedDescription
            }
        }
    }

    func cancelRunningCommand() {
        activeCommandID = UUID()
        activeCommandTask?.cancel()
        activeCommandTask = nil
        isRunningCommand = false
    }

    func dismissCommandSheet() {
        cancelRunningCommand()
        pendingCommand = nil
    }

    /// Strips partial `<guided_actions>` tags from live streaming text so raw JSON never flashes in the UI.
    var visibleStreamingText: String {
        if let range = streamingText.range(of: "<guided") {
            return String(streamingText[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return streamingText
    }

    private static func extractPathURL(from prompt: String) -> URL? {
        let prefixes = ["~/", "/Users/", "/Library/", "/Applications/", "/opt/"]

        // 1. Check quoted paths first (supports spaces inside quotes)
        let quoteChars: [Character] = ["\"", "'", "`"]
        for q in quoteChars {
            let parts = prompt.split(separator: q, omittingEmptySubsequences: false)
            for idx in stride(from: 1, to: parts.count, by: 2) {
                let candidate = String(parts[idx]).trimmingCharacters(in: .whitespacesAndNewlines)
                if prefixes.contains(where: { candidate.hasPrefix($0) }) {
                    let expanded = (candidate as NSString).expandingTildeInPath
                    if FileManager.default.fileExists(atPath: expanded) {
                        return URL(fileURLWithPath: expanded)
                    }
                }
            }
        }

        // 2. Scan from each known prefix across whitespace-containing segments, trimming trailing words
        for prefix in prefixes {
            var searchStart = prompt.startIndex
            while let range = prompt.range(of: prefix, range: searchStart..<prompt.endIndex) {
                let rest = String(prompt[range.lowerBound...])
                    .components(separatedBy: CharacterSet(charactersIn: "\n\r?,;"))
                    .first ?? ""
                var words = rest.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
                while !words.isEmpty {
                    let joined = words.joined(separator: " ")
                        .trimmingCharacters(in: CharacterSet(charactersIn: ".,:;()[]\"'`"))
                    let expanded = (joined as NSString).expandingTildeInPath
                    if FileManager.default.fileExists(atPath: expanded) {
                        return URL(fileURLWithPath: expanded)
                    }
                    words.removeLast()
                }
                searchStart = range.upperBound
            }
        }
        return nil
    }

    private static func buildSystemSummary(report: AuditReport?) -> String {
        guard let report else { return "System vitals not loaded yet." }
        let disk = DiskMetrics.parse(apfsData: report.apfsData)
        let swap = SwapMetrics.parse(swapUsage: report.swapUsage)
        let uptime = UptimeMetrics.parse(uptimeRaw: report.uptimeRaw)
        let topApps = report.topMemoryApps.prefix(5).map { "\($0.app) (\($0.ramMb))" }.joined(separator: ", ")
        return """
        APFS Storage: \(String(format: "%.1f GB free / %.1f GB total (%.0f%% used)", disk.freeGB, disk.totalGB, disk.usedRatio * 100))
        Swap: \(swap.usedText) · Uptime: \(uptime.summary) (Load \(uptime.loadAverage))
        Finder Trash: \(report.trashSizeHuman) · Local APFS Snapshots: \(report.snapshots.count)
        Top Memory Apps: \(topApps)
        """
    }

    private static func buildDustySummary(dustyReport: DustyReport?) -> String {
        guard let dusty = dustyReport else { return "" }
        var lines: [String] = []
        if !dusty.unusedApps.isEmpty {
            let topApps = dusty.unusedApps.prefix(10).map { "\($0.name) (\($0.sizeHuman), \($0.ageDescription))" }
            lines.append("Unused Apps (\(dusty.appThresholdDays)d+ untouched, \(dusty.unusedApps.count) total): " + topApps.joined(separator: "; "))
        }
        if !dusty.staleDownloads.isEmpty {
            let topDL = dusty.staleDownloads.prefix(10).map { "\($0.name) (\($0.sizeHuman), \($0.ageDescription))" }
            lines.append("Stale Downloads (\(dusty.downloadThresholdDays)d+ untouched, \(dusty.staleDownloads.count) total): " + topDL.joined(separator: "; "))
        }
        return lines.joined(separator: "\n")
    }
}
