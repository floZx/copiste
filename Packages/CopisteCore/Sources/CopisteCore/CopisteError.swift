import Foundation

public enum CopisteError: LocalizedError, Equatable {
    case missingTools
    case commandFailed(command: String, output: String)
    case noVersionFound
    case onnxRuntimeNotFromMicrosoft
    case buildProductMissing(String)
    case selfTestFailed(String)
    case engineNotInstalled
    case unsupportedFile(String)
    case readingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingTools:
            return "Les outils de développement d'Apple (Xcode) sont introuvables. Installe Xcode, puis réessaie."
        case .commandFailed(let command, _):
            return "La commande « \(command) » a échoué."
        case .noVersionFound:
            return "Aucune version de ScannerCore n'a été trouvée sur GitHub."
        case .onnxRuntimeNotFromMicrosoft:
            return "Le fichier ONNX Runtime téléchargé n'est pas signé par Microsoft : il n'a pas été utilisé."
        case .buildProductMissing(let name):
            return "La compilation n'a pas produit « \(name) »."
        case .selfTestFailed:
            return "La nouvelle version ne démarre pas : l'ancienne est gardée."
        case .engineNotInstalled:
            return "ScannerCore n'est pas encore installé."
        case .unsupportedFile(let name):
            return "« \(name) » n'est ni un PDF ni une image."
        case .readingFailed(let message):
            return message
        }
    }

    /// Le détail technique, pour le journal.
    public var details: String? {
        switch self {
        case .commandFailed(_, let output), .selfTestFailed(let output): return output
        default: return nil
        }
    }
}
