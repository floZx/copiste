import Foundation
import UniformTypeIdentifiers

public enum OutputNaming {
    /// Les fichiers que Copiste sait lire : PDF et images.
    public static func isSupported(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .pdf) || type.conforms(to: .image)
    }

    public static func isPDF(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension.lowercased())?.conforms(to: .pdf) ?? false
    }

    /// Le MusicXML écrit à côté du fichier lu : « Natacha.musicxml », puis « Natacha 2.musicxml »… s'il existe déjà.
    public static func output(for input: URL, exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        let folder = input.deletingLastPathComponent()
        let base = input.deletingPathExtension().lastPathComponent
        var candidate = folder.appendingPathComponent(base).appendingPathExtension("musicxml")
        var number = 2
        while exists(candidate) {
            candidate = folder.appendingPathComponent("\(base) \(number)").appendingPathExtension("musicxml")
            number += 1
        }
        return candidate
    }

    /// Les fichiers à lire parmi ceux déposés : un dossier donne ses PDF et images (sans descendre plus bas).
    public static func inputs(from urls: [URL]) -> [URL] {
        var result: [URL] = []
        for url in urls {
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { continue }
            if isFolder.boolValue {
                let children = (try? FileManager.default.contentsOfDirectory(
                    at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                result += children.filter(isSupported).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            } else if isSupported(url) {
                result.append(url)
            }
        }
        return result
    }
}
