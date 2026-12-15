import Foundation

/// Runs the locally installed pi CLI in non-interactive mode with only the
/// `web_search` tool enabled, so literature questions can use web search
/// without myleaf storing a separate search API key.
struct PiCLIBackend: AssistantBackend {
    let executablePath: String
    let timeout: TimeInterval

    init(executablePath: String, timeout: TimeInterval = 120) {
        self.executablePath = executablePath
        self.timeout = timeout
    }

    /// Finds pi from an explicit path, common install locations, or a login shell.
    static func resolveExecutable(configuredPath: String) -> String? {
        let fm = FileManager.default
        let trimmed = configuredPath.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidates: [String] = []
        if !trimmed.isEmpty {
            candidates.append((trimmed as NSString).expandingTildeInPath)
        }
        let home = fm.homeDirectoryForCurrentUser.path
        candidates.append(contentsOf: [
            "\(home)/.local/bin/pi",
            "/opt/homebrew/bin/pi",
            "/usr/local/bin/pi",
            "/usr/bin/pi"
        ])
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return whichPi()
    }

    private static func whichPi() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-c", "which pi"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !output.isEmpty,
                  FileManager.default.isExecutableFile(atPath: output) else {
                return nil
            }
            return output
        } catch {
            return nil
        }
    }

    func complete(systemPrompt: String, userPrompt: String) async throws -> String {
        let args = [
            "--print",
            "--no-session",
            "--no-builtin-tools",
            "--no-mcp",
            "--tools", "web_search",
            "--append-system-prompt", systemPrompt,
            userPrompt
        ]

        let cancellation = ProcessCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: self.executablePath)
                    process.arguments = args
                    var environment = ProcessInfo.processInfo.environment
                    let home = FileManager.default.homeDirectoryForCurrentUser.path
                    let pathParts = [
                        "\(home)/.local/bin",
                        "/opt/homebrew/bin",
                        "/usr/local/bin",
                        "/usr/bin",
                        "/bin",
                        "/usr/sbin",
                        "/sbin"
                    ]
                    let existingPath = environment["PATH"] ?? ""
                    environment["PATH"] = (pathParts + [existingPath]).joined(separator: ":")
                    process.environment = environment

                    let outPipe = Pipe()
                    let errPipe = Pipe()
                    process.standardOutput = outPipe
                    process.standardError = errPipe

                    do {
                        try process.run()
                    } catch {
                        continuation.resume(throwing: AssistantError.backendUnavailable(error.localizedDescription))
                        return
                    }
                    cancellation.attach(process)

                    let outBox = DataBox()
                    let errBox = DataBox()
                    let readGroup = DispatchGroup()
                    readGroup.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        outBox.set(outPipe.fileHandleForReading.readDataToEndOfFile())
                        readGroup.leave()
                    }
                    readGroup.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        errBox.set(errPipe.fileHandleForReading.readDataToEndOfFile())
                        readGroup.leave()
                    }

                    let deadline = Date().addingTimeInterval(self.timeout)
                    var timedOut = false
                    while process.isRunning {
                        if Date() > deadline {
                            timedOut = true
                            process.terminate()
                            Thread.sleep(forTimeInterval: 1.0)
                            if process.isRunning {
                                kill(process.processIdentifier, SIGKILL)
                            }
                            break
                        }
                        Thread.sleep(forTimeInterval: 0.05)
                    }
                    process.waitUntilExit()
                    readGroup.wait()

                    if cancellation.isCancelled {
                        continuation.resume(throwing: AssistantError.cancelled)
                        return
                    }
                    if timedOut {
                        continuation.resume(throwing: AssistantError.timeout)
                        return
                    }

                    let stdout = String(data: outBox.value, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let stderr = String(data: errBox.value, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                    guard process.terminationStatus == 0 else {
                        let detail = stderr.isEmpty ? stdout : stderr
                        continuation.resume(throwing: AssistantError.backendUnavailable(
                            detail.isEmpty ? "pi exited with status \(process.terminationStatus)." : detail
                        ))
                        return
                    }
                    guard !stdout.isEmpty else {
                        continuation.resume(throwing: AssistantError.invalidResponse)
                        return
                    }
                    continuation.resume(returning: stdout)
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    private final class DataBox: @unchecked Sendable {
        private let lock = NSLock()
        private var storage = Data()

        var value: Data {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }

        func set(_ data: Data) {
            lock.lock()
            storage = data
            lock.unlock()
        }
    }

    private final class ProcessCancellation: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var cancelled = false

        var isCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func attach(_ process: Process) {
            lock.lock()
            self.process = process
            let shouldCancel = cancelled
            lock.unlock()
            if shouldCancel, process.isRunning {
                process.terminate()
            }
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let running = process
            lock.unlock()
            guard let running, running.isRunning else { return }
            running.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                if running.isRunning {
                    kill(running.processIdentifier, SIGKILL)
                }
            }
        }
    }
}
