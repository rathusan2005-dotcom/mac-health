import Foundation

public enum AdvisorError: LocalizedError, Sendable {
    case agyNotFound
    case notAuthenticated
    case executionFailed(String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .agyNotFound:
            return "Could not find the `agy` CLI. Install Antigravity CLI or check `~/.local/bin/agy`."
        case .notAuthenticated:
            return "Your `agy` session isn't signed in. Run `agy login` in Terminal, then try again."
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

    public init(
        executablePath: String? = nil,
        actionParser: GuidedActionParser = GuidedActionParser()
    ) {
        self.executablePath = executablePath
        self.actionParser = actionParser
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

        final class StreamState: @unchecked Sendable {
            private let lock = NSLock()
            private var lineBuffer = Data()
            private var stderrText = ""
            private var parser = AgyStreamParser()

            func ingestStdout(_ data: Data, onDelta: (@Sendable (String) -> Void)?) {
                var emitted: [String] = []
                lock.lock()
                lineBuffer.append(data)
                while let nlIndex = lineBuffer.firstIndex(of: UInt8(ascii: "\n")) {
                    let lineData = lineBuffer.subdata(in: lineBuffer.startIndex..<nlIndex)
                    lineBuffer.removeSubrange(lineBuffer.startIndex...nlIndex)
                    if let line = String(data: lineData, encoding: .utf8),
                       let delta = parser.consumeLine(line)
                    {
                        emitted.append(delta)
                    }
                }
                lock.unlock()
                for chunk in emitted {
                    onDelta?(chunk)
                }
            }

            func flushStdout(onDelta: (@Sendable (String) -> Void)?) {
                var emitted: String?
                lock.lock()
                if !lineBuffer.isEmpty, let line = String(data: lineBuffer, encoding: .utf8) {
                    emitted = parser.consumeLine(line)
                    lineBuffer.removeAll()
                }
                lock.unlock()
                if let emitted {
                    onDelta?(emitted)
                }
            }

            func ingestStderr(_ data: Data) {
                guard let text = String(data: data, encoding: .utf8) else { return }
                lock.lock()
                stderrText += text
                lock.unlock()
            }

            func snapshot() -> (parser: AgyStreamParser, stderr: String) {
                lock.lock()
                defer { lock.unlock() }
                return (parser, stderrText)
            }
        }

        let state = StreamState()

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            state.ingestStdout(data, onDelta: onDelta)
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            state.ingestStderr(data)
        }

        let (parsedStream, stderrOutput, exitCode): (AgyStreamParser, String, Int32) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                final class Gate: @unchecked Sendable {
                    private let lock = NSLock()
                    private var done = false
                    func claim() -> Bool {
                        lock.lock()
                        defer { lock.unlock() }
                        if done { return false }
                        done = true
                        return true
                    }
                }
                let gate = Gate()

                process.terminationHandler = { proc in
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    let remOut = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    if !remOut.isEmpty { state.ingestStdout(remOut, onDelta: onDelta) }
                    state.flushStdout(onDelta: onDelta)
                    let remErr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    if !remErr.isEmpty { state.ingestStderr(remErr) }

                    let snap = state.snapshot()
                    if gate.claim() {
                        continuation.resume(returning: (snap.parser, snap.stderr, proc.terminationStatus))
                    }
                }

                do {
                    try process.run()
                } catch {
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    if gate.claim() {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            if process.isRunning {
                process.terminate()
            }
        }

        if let err = parsedStream.errorMessage {
            if err.lowercased().contains("login") || err.lowercased().contains("unauthenticated") || err.lowercased().contains("auth") {
                throw AdvisorError.notAuthenticated
            }
            throw AdvisorError.executionFailed(err)
        }

        let rawText = parsedStream.resolvedText
        if exitCode != 0 && rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lowerErr = stderrOutput.lowercased()
            if lowerErr.contains("login") || lowerErr.contains("auth") || lowerErr.contains("not signed in") {
                throw AdvisorError.notAuthenticated
            }
            let detail = stderrOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            throw AdvisorError.executionFailed(detail.isEmpty ? "agy exited with code \(exitCode)." : detail)
        }

        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AdvisorError.emptyResponse
        }

        let parsed = actionParser.parse(rawText)
        return AdvisorReply(conversationID: parsedStream.conversationID, parsed: parsed)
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
