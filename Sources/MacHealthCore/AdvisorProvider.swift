import Darwin
import Foundation

public enum AdvisorError: LocalizedError, Sendable {
    case agyNotFound
    case notAuthenticated
    case timedOut(Int)
    case executionFailed(String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .agyNotFound:
            return "Could not find the `agy` CLI. Install Antigravity CLI or check `~/.local/bin/agy`."
        case .notAuthenticated:
            return "Your `agy` session isn't signed in. Run `agy login` in Terminal, then try again."
        case .timedOut(let seconds):
            return "Advisor timed out after \(seconds)s."
        case .executionFailed(let message):
            return message
        case .emptyResponse:
            return "Advisor returned an empty response."
        }
    }
}

public protocol AdvisorProvider: Sendable {
    func send(
        prompt: String,
        context: ContextPacket,
        mode: AdvisorMode,
        conversationID: String?,
        onDelta: (@Sendable (String) -> Void)?
    ) async throws -> AdvisorReply
}

public struct AgyStreamParser: Sendable {
    public private(set) var conversationID: String?
    public private(set) var accumulatedDeltas: String = ""
    public private(set) var finalResponse: String?
    public private(set) var errorMessage: String?

    public init() {}

    @discardableResult
    public mutating func consumeLine(_ rawLine: String) -> String? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8) else {
            return nil
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let cid = obj["conversation_id"] as? String, !cid.isEmpty {
            conversationID = cid
        }

        guard let event = obj["event"] as? String else { return nil }

        switch event {
        case "init":
            return nil

        case "step_update":
            guard let step = obj["step_update"] as? [String: Any] else { return nil }
            if let cid = step["conversation_id"] as? String, !cid.isEmpty {
                conversationID = cid
            }
            if let stepType = step["step_type"] as? String,
               stepType == "agent_response",
               let delta = step["text_delta"] as? String,
               !delta.isEmpty
            {
                accumulatedDeltas += delta
                return delta
            }
            return nil

        case "result":
            guard let res = obj["result"] as? [String: Any] else { return nil }
            if let cid = res["conversation_id"] as? String, !cid.isEmpty {
                conversationID = cid
            }
            if let status = res["status"] as? String, status.uppercased() != "SUCCESS" {
                let err = (res["error"] as? String) ?? (res["message"] as? String) ?? "Advisor exited with status \(status)."
                errorMessage = err
            }
            if let response = res["response"] as? String, !response.isEmpty {
                finalResponse = response
            }
            return nil

        case "error":
            if let msg = (obj["message"] as? String) ?? (obj["error"] as? String) {
                errorMessage = msg
            }
            return nil

        default:
            return nil
        }
    }

    public var resolvedText: String {
        if let finalResponse, !finalResponse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return finalResponse
        }
        return accumulatedDeltas
    }
}

public struct AgyCLIProvider: AdvisorProvider {
    private let executablePath: String?
    private let actionParser: GuidedActionParser
    private let timeoutSeconds: Int

    public init(
        executablePath: String? = nil,
        actionParser: GuidedActionParser = GuidedActionParser(),
        timeoutSeconds: Int = 180
    ) {
        self.executablePath = executablePath
        self.actionParser = actionParser
        self.timeoutSeconds = timeoutSeconds
    }

    public func send(
        prompt: String,
        context: ContextPacket,
        mode: AdvisorMode,
        conversationID: String?,
        onDelta: (@Sendable (String) -> Void)? = nil
    ) async throws -> AdvisorReply {
        guard let binary = resolveAgyBinary() else {
            throw AdvisorError.agyNotFound
        }

        let fullPrompt = context.renderPrompt(userQuestion: prompt)

        var args: [String] = [
            "--output-format", "stream-json",
            "--disable-slash-commands",
            "--model", mode.modelID,
        ]
        if let conversationID, !conversationID.isEmpty {
            args.append(contentsOf: ["--conversation", conversationID])
        }
        args.append(contentsOf: ["-p", fullPrompt])

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = args
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = FileHandle.nullDevice

        var env = ProcessInfo.processInfo.environment
        let extraPaths = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin").path,
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
        ]
        let existingPath = env["PATH"] ?? ""
        env["PATH"] = (extraPaths + [existingPath]).joined(separator: ":")
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let serialQueue = DispatchQueue(label: "com.rath.MacHealth.agy-stream")

        final class StreamCoordinator: @unchecked Sendable {
            private let lock = NSLock()
            private var started = false
            private var cancelled = false
            private var finished = false
            var lineBuffer = Data()
            var stderrData = Data()
            var parser = AgyStreamParser()

            func markStartedIfNotCancelled() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if cancelled { return false }
                started = true
                return true
            }

            func markCancelled() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                cancelled = true
                return started
            }

            func isCancelled() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                return cancelled
            }

            func claimCompletion() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if finished { return false }
                finished = true
                return true
            }
        }

        let coord = StreamCoordinator()

        let terminateWithKillFallback: @Sendable () -> Void = {
            guard process.isRunning else { return }
            let pid = process.processIdentifier
            process.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.0) {
                if process.isRunning && pid > 0 {
                    kill(pid, SIGKILL)
                }
            }
        }

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            serialQueue.async {
                coord.lineBuffer.append(data)
                while let nlIndex = coord.lineBuffer.firstIndex(of: UInt8(ascii: "\n")) {
                    let lineData = coord.lineBuffer.subdata(in: coord.lineBuffer.startIndex..<nlIndex)
                    coord.lineBuffer.removeSubrange(coord.lineBuffer.startIndex...nlIndex)
                    if let line = String(data: lineData, encoding: .utf8),
                       let delta = coord.parser.consumeLine(line)
                    {
                        onDelta?(delta)
                    }
                }
            }
        }

        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            serialQueue.async {
                coord.stderrData.append(data)
            }
        }

        let timeout = timeoutSeconds
        let (parsedStream, stderrOutput, exitCode): (AgyStreamParser, String, Int32) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
                timer.schedule(deadline: .now() + .seconds(timeout))
                timer.setEventHandler {
                    _ = coord.markCancelled()
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    terminateWithKillFallback()
                    if coord.claimCompletion() {
                        continuation.resume(throwing: AdvisorError.timedOut(timeout))
                    }
                }
                timer.resume()

                process.terminationHandler = { proc in
                    timer.cancel()
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil

                    serialQueue.async {
                        if !coord.lineBuffer.isEmpty, let line = String(data: coord.lineBuffer, encoding: .utf8) {
                            if let delta = coord.parser.consumeLine(line) {
                                onDelta?(delta)
                            }
                            coord.lineBuffer.removeAll()
                        }
                        let stderrText = String(data: coord.stderrData, encoding: .utf8) ?? ""
                        let parserCopy = coord.parser
                        guard coord.claimCompletion() else { return }
                        if coord.isCancelled() {
                            continuation.resume(throwing: CancellationError())
                        } else {
                            continuation.resume(returning: (parserCopy, stderrText, proc.terminationStatus))
                        }
                    }
                }

                guard coord.markStartedIfNotCancelled() else {
                    timer.cancel()
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    if coord.claimCompletion() {
                        continuation.resume(throwing: CancellationError())
                    }
                    return
                }

                do {
                    try process.run()
                } catch {
                    timer.cancel()
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    if coord.claimCompletion() {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            let wasStarted = coord.markCancelled()
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            if wasStarted {
                terminateWithKillFallback()
            }
        }

        try Task.checkCancellation()

        if let err = parsedStream.errorMessage {
            if Self.isExplicitAuthError(err) {
                throw AdvisorError.notAuthenticated
            }
            throw AdvisorError.executionFailed(err)
        }

        if exitCode != 0 && parsedStream.finalResponse == nil {
            if Self.isExplicitAuthError(stderrOutput) {
                throw AdvisorError.notAuthenticated
            }
            let detail = stderrOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            throw AdvisorError.executionFailed(detail.isEmpty ? "agy exited with code \(exitCode)." : detail)
        }

        let rawText = parsedStream.resolvedText
        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AdvisorError.emptyResponse
        }

        let parsed = actionParser.parse(rawText)
        return AdvisorReply(conversationID: parsedStream.conversationID, parsed: parsed)
    }

    private static func isExplicitAuthError(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("not signed in")
            || lower.contains("unauthenticated")
            || lower.contains("agy login")
            || lower.contains("please sign in")
    }

    private func resolveAgyBinary() -> String? {
        if let executablePath, FileManager.default.isExecutableFile(atPath: executablePath) {
            return executablePath
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
