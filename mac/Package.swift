// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Estudio",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "EstudioCore"),
        .executableTarget(name: "Estudio", dependencies: ["EstudioCore"]),
        .executableTarget(name: "ColdTurkeyFalso"),
        .executableTarget(name: "Pruebas", dependencies: ["EstudioCore"]),
    ]
)
