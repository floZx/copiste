import XCTest
@testable import CopisteCore

final class VersionTests: XCTestCase {
    func testComparesNumerically() {
        XCTAssertLessThan(Version("0.1.9")!, Version("0.1.10")!)
        XCTAssertLessThan(Version("0.1.31")!, Version("0.2")!)
        XCTAssertEqual(Version("v1.2.0")!, Version("1.2")!)
    }

    func testLatestIgnoresNonVersions() {
        XCTAssertEqual(Version.latest(in: ["0.1.9", "0.1.31", "test", "0.1.28", "nightly-1"]), "0.1.31")
        XCTAssertNil(Version.latest(in: ["main", ""]))
    }

    func testTagsFromLsRemote() {
        let output = "abc\trefs/tags/0.1.30\ndef\trefs/tags/0.1.31\n"
        XCTAssertEqual(Version.tags(fromLsRemote: output), ["0.1.30", "0.1.31"])
    }
}

final class PackagePatcherTests: XCTestCase {
    let manifest = """
    targets: [
        .binaryTarget(
            name: "onnxruntime",
            url: "https://download.onnxruntime.ai/pod-archive-onnxruntime-c-1.27.0.zip",
            checksum: "8c74edd600eafc3055de9e8f7a9602afee44ed516913cb5e132bca02cc34622c"),
        .target(name: "OnnxRuntimeBindings"),
    ]
    """

    func testReadsPinnedVersion() {
        XCTAssertEqual(PackagePatcher.pin(in: manifest)?.version, "1.27.0")
    }

    func testReplacesDownloadByLocalFramework() throws {
        let patched = try XCTUnwrap(PackagePatcher.patched(manifest, localPath: ".copiste/onnxruntime.xcframework"))
        XCTAssertTrue(patched.contains(#".binaryTarget(name: "onnxruntime", path: ".copiste/onnxruntime.xcframework")"#))
        XCTAssertFalse(patched.contains("download.onnxruntime.ai"))
        XCTAssertTrue(patched.contains(#".target(name: "OnnxRuntimeBindings")"#))
    }

    func testLeavesUnknownManifestAlone() {
        XCTAssertNil(PackagePatcher.pin(in: "let package = Package(name: \"x\")"))
    }
}

final class ReadingSummaryTests: XCTestCase {
    func testParsesScannerCheckOutput() {
        let output = """
        Combining 3 pages
        BARS: 22 bars placed on 3 pages
        READ PASS: 12 chords in the score (accepted 12, unusual 0, blocked 0), chords 1.20s, total 13.71s
        HEADER: title="Natacha" composer="" arranger="" tempo="" bpm=0 unit=
        """
        XCTAssertEqual(ReadingSummary.parse(output), ReadingSummary(chords: 12, seconds: 13.71, title: "Natacha"))
    }

    func testNoSummaryWithoutPass() {
        XCTAssertNil(ReadingSummary.parse("Usage: ScannerCheck …"))
    }
}

final class OutputNamingTests: XCTestCase {
    func testWritesBesideTheInput() {
        let input = URL(fileURLWithPath: "/Partitions/Natacha.pdf")
        XCTAssertEqual(OutputNaming.output(for: input, exists: { _ in false }).path, "/Partitions/Natacha.musicxml")
    }

    func testNeverOverwrites() {
        let input = URL(fileURLWithPath: "/Partitions/Natacha.pdf")
        let taken: Set<String> = ["/Partitions/Natacha.musicxml", "/Partitions/Natacha 2.musicxml"]
        XCTAssertEqual(OutputNaming.output(for: input, exists: { taken.contains($0.path) }).path, "/Partitions/Natacha 3.musicxml")
    }

    func testSupportedFiles() {
        XCTAssertTrue(OutputNaming.isSupported(URL(fileURLWithPath: "/a/b.PDF")))
        XCTAssertTrue(OutputNaming.isSupported(URL(fileURLWithPath: "/a/photo.jpg")))
        XCTAssertFalse(OutputNaming.isSupported(URL(fileURLWithPath: "/a/b.musicxml")))
    }
}

final class ShellTests: XCTestCase {
    func testStreamsLinesAndStatus() async throws {
        let lines = LockedLines()
        let result = try await Shell.run("/bin/sh", ["-c", "echo un; echo deux 1>&2; exit 3"], onLine: { lines.add($0) })
        XCTAssertEqual(result.status, 3)
        XCTAssertEqual(lines.all.sorted(), ["deux", "un"])
    }
}

final class LockedLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return lines }
}
