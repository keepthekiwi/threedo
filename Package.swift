// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "ThreeDo",
    platforms: [.macOS(.v14)],
    targets: [
        // Reine Logik ohne Oberfläche: die 3er-Regel, Tageswechsel, Speichern, Aufbau der Liste.
        .target(name: "ThreeDoCore", swiftSettings: strict),
        // Die App selbst (AppKit, kein SwiftUI, kein WebKit, kein Netzwerk).
        .executableTarget(name: "ThreeDo", dependencies: ["ThreeDoCore"], swiftSettings: strict),
        .testTarget(name: "ThreeDoCoreTests", dependencies: ["ThreeDoCore"], swiftSettings: strict),
    ]
)
