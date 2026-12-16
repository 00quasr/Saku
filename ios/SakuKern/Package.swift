// swift-tools-version: 6.0
// Modelle und Schnittstelle der App ohne Oberfläche: `swift test` prüft sie auf dem Mac, ohne Simulator.
// Die App selbst bindet dieselben Quelldateien direkt ein (Saku.xcodeproj), nicht als Paket.
import PackageDescription

let package = Package(
    name: "SakuKern",
    platforms: [.iOS(.v18), .macOS(.v14)],
    targets: [
        .target(name: "SakuKern"),
        .testTarget(name: "SakuKernTests", dependencies: ["SakuKern"], resources: [.copy("Beispiele")]),
    ],
    swiftLanguageModes: [.v5]
)
