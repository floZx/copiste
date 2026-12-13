import Foundation

/// Un numéro de version « 0.1.31 » (un « v » devant est accepté), comparable chiffre par chiffre.
public struct Version: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]
    public let text: String

    public init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let digits = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        let pieces = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard !pieces.isEmpty, pieces.count <= 4 else { return nil }
        var parts: [Int] = []
        for piece in pieces {
            guard let value = Int(piece), value >= 0 else { return nil }
            parts.append(value)
        }
        self.parts = parts
        self.text = trimmed
    }

    public var description: String { text }

    public static func < (lhs: Version, rhs: Version) -> Bool {
        for index in 0..<max(lhs.parts.count, rhs.parts.count) {
            let left = index < lhs.parts.count ? lhs.parts[index] : 0
            let right = index < rhs.parts.count ? rhs.parts[index] : 0
            if left != right { return left < right }
        }
        return false
    }

    public static func == (lhs: Version, rhs: Version) -> Bool { !(lhs < rhs) && !(rhs < lhs) }

    /// La plus haute version parmi des étiquettes git ; les étiquettes qui ne sont pas des versions sont ignorées.
    public static func latest(in tags: [String]) -> String? {
        tags.compactMap(Version.init).max()?.text
    }

    /// Les étiquettes lues dans la sortie de `git ls-remote --tags --refs`.
    public static func tags(fromLsRemote output: String) -> [String] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let reference = line.split(separator: "\t").last, reference.hasPrefix("refs/tags/") else { return nil }
            return String(reference.dropFirst("refs/tags/".count))
        }
    }
}
