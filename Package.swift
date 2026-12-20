// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OmegaDiag",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "KW71", targets: ["KW71"])],
    targets: [
        .target(name: "KW71"),
        .executableTarget(name: "omegadiag", dependencies: ["KW71"]),
        .executableTarget(name: "OmegaDiagApp", dependencies: ["KW71"]),
        .testTarget(name: "KW71Tests", dependencies: ["KW71"]),
    ]
)
