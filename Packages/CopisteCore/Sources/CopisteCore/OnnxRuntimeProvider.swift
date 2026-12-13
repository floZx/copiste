import Foundation

/// Fournit ONNX Runtime (le moteur qui fait tourner les modèles d'IA) sous la forme qu'attend ScannerCore,
/// à partir de la version Mac que Microsoft publie sur GitHub. Le fichier n'est gardé que s'il est signé
/// par Microsoft.
public enum OnnxRuntimeProvider {
    /// L'identifiant d'équipe Apple de Microsoft, qui signe ses bibliothèques ONNX Runtime pour Mac.
    static let microsoftTeam = "UBF8T346G9"

    static var architecture: String {
        #if arch(arm64)
        "arm64"
        #else
        "x86_64"
        #endif
    }

    public static func downloadURL(version: String) -> URL {
        URL(string: "https://github.com/microsoft/onnxruntime/releases/download/v\(version)/onnxruntime-osx-\(architecture)-\(version).tgz")!
    }

    /// Le `onnxruntime.xcframework` de cette version, téléchargé et emballé au besoin.
    public static func xcframework(
        version: String, paths: EnginePaths, log: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        let folder = paths.onnxCache.appendingPathComponent(version, isDirectory: true)
        let result = folder.appendingPathComponent("onnxruntime.xcframework", isDirectory: true)
        if FileManager.default.fileExists(atPath: result.path) {
            log("ONNX Runtime \(version) déjà prêt.")
            return result
        }

        let work = paths.onnxCache.appendingPathComponent("\(version).travail", isDirectory: true)
        try? FileManager.default.removeItem(at: work)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let url = downloadURL(version: version)
        log("Téléchargement d'ONNX Runtime \(version) depuis GitHub (Microsoft)…")
        let (downloaded, response) = try await URLSession.shared.download(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw CopisteError.commandFailed(command: "téléchargement de \(url.lastPathComponent)", output: "HTTP \(http.statusCode)")
        }
        let archive = work.appendingPathComponent("onnxruntime.tgz")
        try FileManager.default.moveItem(at: downloaded, to: archive)
        try await Shell.check("/usr/bin/tar", ["xzf", archive.path, "-C", work.path])

        let unpacked = work.appendingPathComponent("onnxruntime-osx-\(architecture)-\(version)", isDirectory: true)
        let library = unpacked.appendingPathComponent("lib/libonnxruntime.\(version).dylib")
        let headers = unpacked.appendingPathComponent("include", isDirectory: true)

        let signature = try await Shell.run("/usr/bin/codesign", ["-dv", library.path])
        guard signature.output.contains("TeamIdentifier=\(microsoftTeam)") else {
            throw CopisteError.onnxRuntimeNotFromMicrosoft
        }
        log("Signature Microsoft vérifiée.")

        // Un framework macOS « onnxruntime » : ScannerCore inclut ses en-têtes sous la forme <onnxruntime/…>.
        let framework = work.appendingPathComponent("fw/onnxruntime.framework", isDirectory: true)
        let versionA = framework.appendingPathComponent("Versions/A", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: versionA.appendingPathComponent("Resources"), withIntermediateDirectories: true)
        try fm.copyItem(at: headers, to: versionA.appendingPathComponent("Headers"))
        let binary = versionA.appendingPathComponent("onnxruntime")
        try fm.copyItem(at: library, to: binary)
        try await Shell.check("/usr/bin/xcrun", ["install_name_tool", "-id", "@rpath/onnxruntime.framework/Versions/A/onnxruntime", binary.path])
        // Changer le nom interne invalide la signature de Microsoft (vérifiée plus haut) : signature locale.
        try await Shell.check("/usr/bin/codesign", ["--force", "--sign", "-", binary.path])
        let info: [String: String] = [
            "CFBundleExecutable": "onnxruntime",
            "CFBundleIdentifier": "com.microsoft.onnxruntime",
            "CFBundlePackageType": "FMWK",
            "CFBundleShortVersionString": version,
            "CFBundleVersion": version,
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: versionA.appendingPathComponent("Resources/Info.plist"))
        try fm.createSymbolicLink(atPath: framework.appendingPathComponent("Versions/Current").path, withDestinationPath: "A")
        for name in ["onnxruntime", "Headers", "Resources"] {
            try fm.createSymbolicLink(atPath: framework.appendingPathComponent(name).path, withDestinationPath: "Versions/Current/\(name)")
        }

        let staged = work.appendingPathComponent("onnxruntime.xcframework", isDirectory: true)
        try await Shell.check("/usr/bin/xcrun", ["xcodebuild", "-create-xcframework", "-framework", framework.path, "-output", staged.path])
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try fm.moveItem(at: staged, to: result)
        log("ONNX Runtime \(version) prêt.")
        return result
    }
}
