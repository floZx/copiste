import Foundation

/// Ce que ScannerCheck annonce à la fin d'une lecture.
public struct ReadingSummary: Equatable, Sendable {
    public var chords: Int?
    public var seconds: Double?
    public var title: String?

    public init(chords: Int? = nil, seconds: Double? = nil, title: String? = nil) {
        self.chords = chords
        self.seconds = seconds
        self.title = title
    }

    /// Lit les lignes « READ PASS: 12 chords … total 13.71s » et « HEADER: title="…" … » de ScannerCheck.
    public static func parse(_ output: String) -> ReadingSummary? {
        var summary = ReadingSummary()
        var found = false
        for line in output.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("READ PASS:") {
                found = true
                summary.chords = firstNumber(after: "READ PASS:", in: line).map { Int($0) }
                summary.seconds = firstNumber(after: "total ", in: line)
            } else if line.hasPrefix("HEADER:"), let title = quoted(after: "title=", in: line), !title.isEmpty {
                summary.title = title
            }
        }
        return found ? summary : nil
    }

    private static func firstNumber(after marker: String, in line: String) -> Double? {
        guard let start = line.range(of: marker)?.upperBound else { return nil }
        let digits = line[start...].drop(while: { $0 == " " }).prefix(while: { $0.isNumber || $0 == "." })
        return Double(digits)
    }

    private static func quoted(after marker: String, in line: String) -> String? {
        guard let start = line.range(of: marker + "\"")?.upperBound,
              let end = line[start...].firstIndex(of: "\"") else { return nil }
        return String(line[start..<end])
    }
}
