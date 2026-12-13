// swift-tools-version: 6.0
import PackageDescription

// Le moteur de Copiste : installe et met à jour ScannerCore (lecteur copista-2m) depuis GitHub,
// puis s'en sert pour lire des PDF et des images de partitions en MusicXML.
let package = Package(
    name: "CopisteCore",
    defaultLocalization: "fr",
    platforms: [.macOS(.v15)],
    products: [.library(name: "CopisteCore", targets: ["CopisteCore"])],
    targets: [
        .target(name: "CopisteCore"),
        .testTarget(name: "CopisteCoreTests", dependencies: ["CopisteCore"]),
    ],
    swiftLanguageModes: [.v5]
)
