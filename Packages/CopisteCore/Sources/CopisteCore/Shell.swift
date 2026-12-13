import Foundation

/// Résultat d'une commande : son code de sortie et tout ce qu'elle a écrit (sortie et erreurs mêlées).
public struct CommandResult: Sendable {
    public let status: Int32
    public let output: String
}

/// Lance des commandes (git, swift, codesign…) et transmet leur sortie ligne par ligne.
public enum Shell {
    /// Chemin de recherche des outils : l'app est lancée par le Finder, sans le PATH du terminal.
    static let searchPath = "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"

    public static func run(
        _ executable: String,
        _ arguments: [String],
        in directory: URL? = nil,
        onLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            if let directory { process.currentDirectoryURL = directory }
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = searchPath
            process.environment = environment

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice

            let buffer = LineBuffer(onLine: onLine)
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    handle.readabilityHandler = nil
                } else {
                    buffer.append(data)
                }
            }
            process.terminationHandler = { finished in
                pipe.fileHandleForReading.readabilityHandler = nil
                buffer.append(pipe.fileHandleForReading.readDataToEndOfFile())
                buffer.finish()
                continuation.resume(returning: CommandResult(status: finished.terminationStatus, output: buffer.text))
            }
            do {
                try process.run()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }

    /// Comme `run`, mais échoue si la commande ne se termine pas par 0.
    @discardableResult
    public static func check(
        _ executable: String,
        _ arguments: [String],
        in directory: URL? = nil,
        onLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        let result = try await run(executable, arguments, in: directory, onLine: onLine)
        guard result.status == 0 else {
            let name = URL(fileURLWithPath: executable).lastPathComponent
            let command = ([name] + arguments.prefix(3)).joined(separator: " ")
            throw CopisteError.commandFailed(command: command, output: result.output)
        }
        return result.output
    }
}

/// Accumule la sortie d'une commande et la découpe en lignes.
final class LineBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = Data()
    private var all = Data()
    private let onLine: (@Sendable (String) -> Void)?
    /// Au-delà, on ne garde que la fin : `swift build` peut être bavard.
    private let limit = 4_000_000

    init(onLine: (@Sendable (String) -> Void)?) { self.onLine = onLine }

    func append(_ data: Data) {
        guard !data.isEmpty else { return }
        var lines: [String] = []
        lock.lock()
        all.append(data)
        if all.count > limit { all.removeFirst(all.count - limit) }
        pending.append(data)
        while let index = pending.firstIndex(where: { $0 == 10 || $0 == 13 }) {
            let line = pending[pending.startIndex..<index]
            pending.removeSubrange(pending.startIndex...index)
            if !line.isEmpty { lines.append(String(decoding: line, as: UTF8.self)) }
        }
        lock.unlock()
        lines.forEach { onLine?($0) }
    }

    func finish() {
        lock.lock()
        let rest = pending
        pending.removeAll()
        lock.unlock()
        if !rest.isEmpty { onLine?(String(decoding: rest, as: UTF8.self)) }
    }

    var text: String {
        lock.lock()
        defer { lock.unlock() }
        return String(decoding: all, as: UTF8.self)
    }
}
