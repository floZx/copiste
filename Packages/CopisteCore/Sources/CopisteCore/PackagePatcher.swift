import Foundation

/// La version d'ONNX Runtime que ScannerCore demande, et l'adresse d'où il veut la télécharger.
public struct OnnxPin: Equatable, Sendable {
    public let version: String
    public let url: String
}

/// ScannerCore télécharge ONNX Runtime depuis download.onnxruntime.ai, dont le certificat a été invalide
/// (décembre 2026). Copiste remplace ce téléchargement par la même version, publiée par Microsoft sur GitHub
/// et vérifiée, rangée dans la copie locale du code.
public enum PackagePatcher {
    static let pattern =
        #"\.binaryTarget\(\s*name:\s*"onnxruntime",\s*url:\s*"([^"]*?onnxruntime-c-([0-9]+(?:\.[0-9]+)*)\.zip)",\s*checksum:\s*"[0-9a-fA-F]+"\s*\)"#

    public static func pin(in manifest: String) -> OnnxPin? {
        guard let match = firstMatch(in: manifest),
              let url = Range(match.range(at: 1), in: manifest),
              let version = Range(match.range(at: 2), in: manifest) else { return nil }
        return OnnxPin(version: String(manifest[version]), url: String(manifest[url]))
    }

    /// Le manifeste avec la cible ONNX Runtime pointant sur `localPath` (relatif au dossier du paquet).
    public static func patched(_ manifest: String, localPath: String) -> String? {
        guard let match = firstMatch(in: manifest), let range = Range(match.range, in: manifest) else { return nil }
        var result = manifest
        result.replaceSubrange(range, with: #".binaryTarget(name: "onnxruntime", path: "\#(localPath)")"#)
        return result
    }

    private static func firstMatch(in manifest: String) -> NSTextCheckingResult? {
        let expression = try! NSRegularExpression(pattern: pattern)
        return expression.firstMatch(in: manifest, range: NSRange(manifest.startIndex..., in: manifest))
    }
}
