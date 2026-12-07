// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MonoPaste",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MonoPaste", targets: ["MonoPaste"])
    ],
    targets: [
        .executableTarget(
            name: "MonoPaste",
            path: "Sources/MonoPaste",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("Vision"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "MonoPasteTests",
            dependencies: ["MonoPaste"],
            path: "Tests/MonoPasteTests"
        )
    ]
)
