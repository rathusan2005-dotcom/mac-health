import Foundation

public struct CommandExecutionResult: Sendable, Equatable {
    public let exitCode: Int32
    public let output: String

    public var succeeded: Bool { exitCode == 0 }

    public init(exitCode: Int32, output: String) {
        self.exitCode = exitCode
        self.output = output
    }
}

public enum GuidedCommandError: LocalizedError, Sendable {
    case blocked(String)
    case timedOut(Int)

    public var errorDescription: String? {
        switch self {
        case .blocked(let reason): return "Blocked: \(reason)"
        case .timedOut(let seconds): return "Command timed out after \(seconds)s."
        }
    }
}

public struct GuidedCommandRunner: Sendable {
    public let validator: GuidedCommandValidator

    public init(validator: GuidedCommandValidator = GuidedCommandValidator()) {
        self.validator = validator
    }

    public func run(
        command: String,
        timeoutSeconds: Int = 120,
        onOutput: (@Sendable (String) -> Void)? = nil
    ) async throws -> CommandExecutionResult {
        if case .blocked(let reason) = validator.classify(command) {
            throw GuidedCommandError.blocked(reason)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // Login shell so Homebrew, pnpm, npm, uv, cargo, etc. are on PATH
        process.arguments = ["-lc", command]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        final class OutputBuffer: @unchecked Sendable {
            private let lock = NSLock()
            private var text = ""
            func append(_ chunk: String) {
                lock.lock()
                text += chunk
                lock.unlock()
            }
            func snapshot() -> String {
                lock.lock()
                defer { lock.unlock() }
                return text
            }
        }
        let buffer = OutputBuffer()

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            buffer.append(chunk)
            onOutput?(chunk)
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                final class CompletionGate: @unchecked Sendable {
                    private let lock = NSLock()
                    private var finished = false
                    func claim() -> Bool {
                        lock.lock()
                        defer { lock.unlock() }
                        if finished { return false }
                        finished = true
                        return true
                    }
                }
                let gate = CompletionGate()

                let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
                timer.schedule(deadline: .now() + .seconds(timeoutSeconds))
                timer.setEventHandler {
                    if gate.claim() {
                        if process.isRunning { process.terminate() }
                        pipe.fileHandleForReading.readabilityHandler = nil
                        continuation.resume(throwing: GuidedCommandError.timedOut(timeoutSeconds))
                    }
                }
                timer.resume()

                process.terminationHandler = { proc in
                    timer.cancel()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    let trailing = pipe.fileHandleForReading.readDataToEndOfFile()
                    if !trailing.isEmpty, let str = String(data: trailing, encoding: .utf8) {
                        buffer.append(str)
                        onOutput?(str)
                    }
                    if gate.claim() {
                        continuation.resume(
                            returning: CommandExecutionResult(
                                exitCode: proc.terminationStatus,
                                output: buffer.snapshot()
                            )
                        )
                    }
                }

                do {
                    try process.run()
                } catch {
                    timer.cancel()
                    pipe.fileHandleForReading.readabilityHandler = nil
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
    }
}
