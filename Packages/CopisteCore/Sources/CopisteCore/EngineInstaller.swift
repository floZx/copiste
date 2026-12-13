import Foundation

/// Installe ScannerCore et le met à jour : récupère le code sur GitHub, le compile, le vérifie, puis le met
/// en service. Tant qu'une nouvelle version n'a pas passé toutes les étapes, l'ancienne reste en service.
public struct EngineInstaller: Sendable {
    public static let repository = "https://github.com/hdi200/ScoreScanner.git"

    public enum Step: String, Sendable {
        case checkingTools = "Vérification des outils d'Apple"
        case downloading = "Téléchargement du code de ScannerCore"
        case onnxRuntime = "Préparation d'ONNX Runtime"
        case building = "Compilation (1 à 2 minutes)"
        case testing = "Vérification de la nouvelle version"
        case finishing = "Mise en service"
    }

    public let paths: EnginePaths

    public init(paths: EnginePaths = .standard) { self.paths = paths }

    /// La dernière version publiée sur GitHub, sans rien télécharger d'autre.
    public func latestVersion() async throws -> String {
        let output = try await Shell.check("/usr/bin/git", ["ls-remote", "--tags", "--refs", Self.repository])
        guard let latest = Version.latest(in: Version.tags(fromLsRemote: output)) else { throw CopisteError.noVersionFound }
        return latest
    }

    /// Installe `version` (par défaut la dernière publiée) et renvoie la version mise en service.
    public func install(
        version requested: String? = nil,
        step: @escaping @Sendable (Step) -> Void,
        log: @escaping @Sendable (String) -> Void
    ) async throws -> InstalledEngine {
        let fm = FileManager.default
        try fm.createDirectory(at: paths.versions, withIntermediateDirectories: true)
        try? fm.removeItem(at: paths.updateLog)
        fm.createFile(atPath: paths.updateLog.path, contents: nil)
        let journal = Journal(url: paths.updateLog)
        let log: @Sendable (String) -> Void = { line in
            journal.write(line)
            log(line)
        }

        step(.checkingTools)
        let swift = try await Shell.run("/usr/bin/xcrun", ["--find", "swift"])
        guard swift.status == 0 else { throw CopisteError.missingTools }

        step(.downloading)
        let source = paths.source
        if fm.fileExists(atPath: source.appendingPathComponent(".git").path) {
            try await Shell.check("/usr/bin/git", ["-C", source.path, "fetch", "--tags", "--force", "--prune", "origin"], onLine: log)
        } else {
            try? fm.removeItem(at: source)
            try await Shell.check("/usr/bin/git", ["clone", Self.repository, source.path], onLine: log)
        }
        let tags = try await Shell.check("/usr/bin/git", ["-C", source.path, "tag", "--list"])
            .split(whereSeparator: \.isNewline).map(String.init)
        guard let version = requested ?? Version.latest(in: tags) else { throw CopisteError.noVersionFound }
        // --force efface la modification locale du manifeste faite à la mise à jour précédente.
        try await Shell.check("/usr/bin/git", ["-C", source.path, "checkout", "--force", "--detach", version], onLine: log)
        let commit = try await Shell.check("/usr/bin/git", ["-C", source.path, "rev-parse", "--short", "HEAD"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        log("ScannerCore \(version) (\(commit))")

        step(.onnxRuntime)
        let manifestURL = source.appendingPathComponent("Package.swift")
        let manifest = try String(contentsOf: manifestURL, encoding: .utf8)
        if let pin = PackagePatcher.pin(in: manifest) {
            let framework = try await OnnxRuntimeProvider.xcframework(version: pin.version, paths: paths, log: log)
            let localFolder = source.appendingPathComponent(".copiste", isDirectory: true)
            let local = localFolder.appendingPathComponent("onnxruntime.xcframework", isDirectory: true)
            try? fm.removeItem(at: localFolder)
            try fm.createDirectory(at: localFolder, withIntermediateDirectories: true)
            try fm.copyItem(at: framework, to: local)
            try PackagePatcher.patched(manifest, localPath: ".copiste/onnxruntime.xcframework")!
                .write(to: manifestURL, atomically: true, encoding: .utf8)
            try excludeFromGit(".copiste/", in: source)
            log("ONNX Runtime \(pin.version) de GitHub utilisé à la place de \(pin.url).")
        } else {
            log("Le manifeste ne demande plus ONNX Runtime comme avant : compilation telle quelle.")
        }

        step(.building)
        try await Shell.check(
            "/usr/bin/xcrun", ["swift", "build", "-c", "release", "--product", "ScannerCheck", "--package-path", source.path],
            onLine: log)
        let binPath = try await Shell.check(
            "/usr/bin/xcrun", ["swift", "build", "-c", "release", "--package-path", source.path, "--show-bin-path"])
            .split(whereSeparator: \.isNewline).last.map(String.init) ?? ""
        let products = URL(fileURLWithPath: binPath, isDirectory: true)

        // La nouvelle version est préparée à part, puis échangée d'un coup.
        let staging = paths.versions.appendingPathComponent("\(version).preparation", isDirectory: true)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        let tool = products.appendingPathComponent("ScannerCheck")
        guard fm.isExecutableFile(atPath: tool.path) else { throw CopisteError.buildProductMissing("ScannerCheck") }
        try fm.copyItem(at: tool, to: staging.appendingPathComponent("ScannerCheck"))
        let extras = (try? fm.contentsOfDirectory(at: products, includingPropertiesForKeys: nil)) ?? []
        for item in extras where item.pathExtension == "framework" || item.pathExtension == "bundle" {
            try fm.copyItem(at: item, to: staging.appendingPathComponent(item.lastPathComponent))
        }
        let models = source.appendingPathComponent("Sources/ScannerCore/Resources/Models", isDirectory: true)
        guard fm.fileExists(atPath: models.path) else { throw CopisteError.buildProductMissing("Models") }
        try fm.copyItem(at: models, to: staging.appendingPathComponent("Models"))

        step(.testing)
        // Sans argument, ScannerCheck affiche son mode d'emploi : il se lance donc avec ses bibliothèques.
        let test = try await Shell.run(staging.appendingPathComponent("ScannerCheck").path, [])
        guard test.output.contains("Usage") else { throw CopisteError.selfTestFailed(test.output) }
        log("La nouvelle version démarre correctement.")

        step(.finishing)
        let previous = InstalledEngine.load(from: paths)
        let destination = paths.versions.appendingPathComponent(version, isDirectory: true)
        try? fm.removeItem(at: destination)
        try fm.moveItem(at: staging, to: destination)
        // À la seconde près : c'est la précision du fichier où la version en service est notée.
        let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let engine = InstalledEngine(version: version, commit: commit, installedAt: now)
        try engine.save(to: paths)
        pruneVersions(keeping: [version, previous?.version].compactMap { $0 })
        log("ScannerCore \(version) en service.")
        return engine
    }

    /// Garde la version en service et la précédente ; efface les autres et les préparations abandonnées.
    func pruneVersions(keeping: [String]) {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(at: paths.versions, includingPropertiesForKeys: nil)) ?? []
        for folder in folders where !keeping.contains(folder.lastPathComponent) {
            try? fm.removeItem(at: folder)
        }
    }

    private func excludeFromGit(_ pattern: String, in repository: URL) throws {
        let exclude = repository.appendingPathComponent(".git/info/exclude")
        let current = (try? String(contentsOf: exclude, encoding: .utf8)) ?? ""
        guard !current.split(whereSeparator: \.isNewline).contains(where: { $0 == pattern }) else { return }
        try FileManager.default.createDirectory(at: exclude.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (current + (current.isEmpty || current.hasSuffix("\n") ? "" : "\n") + pattern + "\n")
            .write(to: exclude, atomically: true, encoding: .utf8)
    }
}

/// Écrit le journal d'une mise à jour sur le disque, ligne par ligne.
final class Journal: @unchecked Sendable {
    private let handle: FileHandle?
    private let lock = NSLock()

    init(url: URL) { handle = try? FileHandle(forWritingTo: url) }

    func write(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        handle?.write(Data((line + "\n").utf8))
    }

    deinit { try? handle?.close() }
}
