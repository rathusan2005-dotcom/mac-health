import Darwin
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
        process.arguments = ["-lc", command]
        process.standardInput = FileHandle.nullDevice

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        let serialQueue = DispatchQueue(label: "com.rath.MacHealth.cmd-runner")

        final class RunCoordinator: @unchecked Sendable {
            private let lock = NSLock()
            private var started = false
            private var cancelled = false
            private var finished = false
            var outputData = Data()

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
        let coord = RunCoordinator()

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

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            serialQueue.async {
                coord.outputData.append(data)
                if let chunk = String(data: data, encoding: .utf8) {
                    onOutput?(chunk)
                }
            }
        }

        let result: CommandExecutionResult = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
                timer.schedule(deadline: .now() + .seconds(timeoutSeconds))
                timer.setEventHandler {
                    _ = coord.markCancelled()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    terminateWithKillFallback()
                    if coord.claimCompletion() {
                        continuation.resume(throwing: GuidedCommandError.timedOut(timeoutSeconds))
                    }
                }
                timer.resume()

                process.terminationHandler = { proc in
                    timer.cancel()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    serialQueue.async {
                        let outputText = String(decoding: coord.outputData, as: UTF8.self)
                        guard coord.claimCompletion() else { return }
                        if coord.isCancelled() {
                            continuation.resume(throwing: CancellationError())
                        } else {
                            continuation.resume(
                                returning: CommandExecutionResult(
                                    exitCode: proc.terminationStatus,
                                    output: outputText
                                )
                            )
                        }
                    }
                }

                guard coord.markStartedIfNotCancelled() else {
                    timer.cancel()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    if coord.claimCompletion() {
                        continuation.resume(throwing: CancellationError())
                    }
                    return
                }

                do {
                    try process.run()
                } catch {
                    timer.cancel()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    if coord.claimCompletion() {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            let wasStarted = coord.markCancelled()
            pipe.fileHandleForReading.readabilityHandler = nil
            if wasStarted {
                terminateWithKillFallback()
            }
        }

        try Task.checkCancellation()
        return result
    }
}
