// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OrielFoundationAttributed",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "OrielFoundationAttributed", type: .dynamic,
                 targets: ["OrielFoundationAttributed"]),
    ],
    targets: [
        .target(name: "ReflectionC", path: "src", sources: ["OrielReflection.c"],
                publicHeadersPath: "."),
        .target(name: "OrielFoundationAttributed", dependencies: ["ReflectionC"],
                path: "src", exclude: ["OrielReflection.c", "OrielReflection.h"],
                swiftSettings: [.unsafeFlags([
                    "-enable-library-evolution",
                    // Keep renamed Foundation declarations in one SIL compilation.
                    "-whole-module-optimization", "-no-emit-module-separately-wmo",
                    "-num-threads", "2",
                ])],
                linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@loader_path"])]),
    ],
    swiftLanguageModes: [.v5]
)
