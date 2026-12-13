import Foundation

/// Où Copiste range ScannerCore : `~/Library/Application Support/Copiste/`.
public struct EnginePaths: Sendable {
    public let root: URL

    public init(root: URL) { self.root = root }

    public static var standard: EnginePaths {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return EnginePaths(root: support.appendingPathComponent("Copiste", isDirectory: true))
    }

    /// La copie du code de ScoreScanner (git), recompilée à chaque mise à jour.
    public var source: URL { root.appendingPathComponent("ScoreScanner", isDirectory: true) }
    /// Une version compilée par dossier : `versions/0.1.31/`.
    public var versions: URL { root.appendingPathComponent("versions", isDirectory: true) }
    /// Les ONNX Runtime de Microsoft déjà téléchargés et vérifiés.
    public var onnxCache: URL { root.appendingPathComponent("onnxruntime", isDirectory: true) }
    /// La version en service.
    public var currentFile: URL { root.appendingPathComponent("version-en-service.json") }
    /// Le journal de la dernière installation ou mise à jour.
    public var updateLog: URL { root.appendingPathComponent("derniere-mise-a-jour.log") }
}

/// Une version compilée de ScannerCore, prête à lire des partitions.
public struct InstalledEngine: Codable, Equatable, Sendable {
    public var version: String
    public var commit: String
    public var installedAt: Date

    public init(version: String, commit: String, installedAt: Date) {
        self.version = version
        self.commit = commit
        self.installedAt = installedAt
    }

    public func folder(in paths: EnginePaths) -> URL { paths.versions.appendingPathComponent(version, isDirectory: true) }
    public func tool(in paths: EnginePaths) -> URL { folder(in: paths).appendingPathComponent("ScannerCheck") }
    public func models(in paths: EnginePaths) -> URL { folder(in: paths).appendingPathComponent("Models", isDirectory: true) }

    public static func load(from paths: EnginePaths) -> InstalledEngine? {
        guard let data = try? Data(contentsOf: paths.currentFile) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let engine = try? decoder.decode(InstalledEngine.self, from: data),
              FileManager.default.isExecutableFile(atPath: engine.tool(in: paths).path) else { return nil }
        return engine
    }

    func save(to paths: EnginePaths) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: paths.currentFile, options: .atomic)
    }
}
