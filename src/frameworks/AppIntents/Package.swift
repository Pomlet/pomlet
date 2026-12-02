// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PomletSwiftUIRuntime",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PomletSwiftUIRuntime", type: .dynamic, targets: ["SwiftUI"]),
    ],
    targets: [
        .systemLibrary(name: "PomletOSLog", path: "SwiftPM/PomletOSLog"),
        // AppKit SDK 26.2 imports SwiftUICore without using its declarations.
        // Keep SDK SwiftUI implementations outside this replacement module.
        .target(name: "SwiftUICore", path: "SwiftPM/SwiftUICore",
                swiftSettings: [.unsafeFlags(["-enable-library-evolution"])]),
        .target(name: "SwiftUI", dependencies: [
                    "PomletOSLog", "SwiftUICore",
                ],
                path: "src/SwiftUI",
                swiftSettings: [.unsafeFlags([
                    "-enable-library-evolution", "-no-emit-module-separately-wmo",
                    "-no-emit-module-separately",
                    // The pinned SDK reuses our opaque keys in SwiftUICore's interface.
                    "-no-verify-emitted-module-interface",
                ])],
                linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@loader_path"])]),
    ],
    swiftLanguageModes: [.v5]
)
