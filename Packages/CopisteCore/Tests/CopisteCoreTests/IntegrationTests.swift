import XCTest
@testable import CopisteCore

/// Installe vraiment ScannerCore depuis GitHub et lit un PDF. Long (plusieurs minutes) et réseau :
/// ne tourne qu'avec COPISTE_INTEGRATION=<dossier de travail> et COPISTE_PDF=<un PDF de partition>.
final class IntegrationTests: XCTestCase {
    func testInstallThenRead() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let root = environment["COPISTE_INTEGRATION"], let pdf = environment["COPISTE_PDF"] else {
            throw XCTSkip("COPISTE_INTEGRATION et COPISTE_PDF non définis")
        }
        let paths = EnginePaths(root: URL(fileURLWithPath: root, isDirectory: true))
        let installer = EngineInstaller(paths: paths)
        let latest = try await installer.latestVersion()
        let engine = try await installer.install(step: { print("ÉTAPE:", $0.rawValue) }, log: { _ in })
        XCTAssertEqual(engine.version, latest)
        XCTAssertEqual(InstalledEngine.load(from: paths), engine)

        let copy = paths.root.appendingPathComponent("essai.pdf")
        let earlier = (try? FileManager.default.contentsOfDirectory(at: paths.root, includingPropertiesForKeys: nil)) ?? []
        for file in earlier where file.lastPathComponent.hasPrefix("essai") { try? FileManager.default.removeItem(at: file) }
        try FileManager.default.copyItem(at: URL(fileURLWithPath: pdf), to: copy)
        let result = try await ScoreConverter(engine: engine, paths: paths).convert(copy)
        XCTAssertEqual(result.output.lastPathComponent, "essai.musicxml")
        let xml = try String(contentsOf: result.output, encoding: .utf8)
        XCTAssertTrue(xml.contains("<score-partwise"))
        print("RÉSUMÉ:", result.summary as Any)

        // Une deuxième installation de la même version doit réussir (mise à jour sur place).
        let again = try await installer.install(version: latest, step: { _ in }, log: { _ in })
        XCTAssertEqual(again.version, latest)
    }
}
