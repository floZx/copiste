import Foundation

/// Lit une partition (PDF ou image) en MusicXML avec la version de ScannerCore en service :
/// notes, noms d'accords et textes, entièrement sur le Mac.
public struct ScoreConverter: Sendable {
    public let engine: InstalledEngine
    public let paths: EnginePaths

    public init(engine: InstalledEngine, paths: EnginePaths = .standard) {
        self.engine = engine
        self.paths = paths
    }

    public struct Result: Sendable {
        public let output: URL
        public let summary: ReadingSummary?
        public let log: String
    }

    /// Écrit le MusicXML à côté de `input` (« Nom.musicxml », ou « Nom 2.musicxml » s'il existe déjà).
    public func convert(_ input: URL, onLine: (@Sendable (String) -> Void)? = nil) async throws -> Result {
        guard OutputNaming.isSupported(input) else { throw CopisteError.unsupportedFile(input.lastPathComponent) }
        let mode = OutputNaming.isPDF(input) ? "--read-pdf" : "--read-image"

        // ScannerCheck écrit à côté de sa sortie un fichier « .bars.json » : on travaille dans un dossier temporaire.
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("Copiste-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let temporary = work.appendingPathComponent("lecture.musicxml")

        let result = try await Shell.run(
            engine.tool(in: paths).path,
            [mode, input.path, engine.models(in: paths).path, temporary.path],
            in: work, onLine: onLine)
        guard result.status == 0, fm.fileExists(atPath: temporary.path) else {
            let last = result.output.split(whereSeparator: \.isNewline).last.map(String.init) ?? ""
            throw CopisteError.readingFailed(last.isEmpty ? "La lecture a échoué." : "La lecture a échoué : \(last)")
        }
        let output = OutputNaming.output(for: input)
        try fm.moveItem(at: temporary, to: output)
        return Result(output: output, summary: ReadingSummary.parse(result.output), log: result.output)
    }
}
