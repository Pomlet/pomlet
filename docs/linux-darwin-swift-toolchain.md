# Build Darwin Swift providers on Linux

Provider compilation runs on Linux. The macOS SDK and Darwin compatibility
archives are provisioned once as user supplied inputs; builds do not invoke SSH
or a Mac compiler. Deployment and execution in Darling remain separate steps.

## Proven versions and inputs

| Component | Proven version |
| --- | --- |
| Linux Swift compiler | Swift 6.2.4, Ubuntu 24.04 x86_64 release |
| Darwin SDK | macOS 26.2 from Apple Command Line Tools |
| Mach-O linker | LLVM `ld64.lld` 21.1.8 |
| Output target | `x86_64-apple-macosx14.0` |

The compiler archive is 1,008,510,904 bytes. Its official download is
https://download.swift.org/swift-6.2.4-release/ubuntu2404/swift-6.2.4-RELEASE/swift-6.2.4-RELEASE-ubuntu24.04.tar.gz
and its recorded SHA256 is
`15608c4fa0364ef906014343d81639cf58169e8a40de2b2d3503c3f35a8bb66d`.
Keep and verify this archive locally before extraction.

The SDK input must contain its headers, framework/module maps, text Swift
interfaces and `.tbd` libraries. Copying only headers is insufficient. The tested
SDK occupies approximately 806 MiB; its compressed input archive was 112 MiB.
SDK archives are user supplied and are not redistributed by the build recipes.

Also provision these files from the matching Apple toolchain's
`usr/lib/swift/macosx` directory into the Linux toolchain's same directory:

- `libcxxshim.h`, `libcxxshim.modulemap`, `libcxxstdlibshim.h`
- `libswiftCompatibility50.a`, `libswiftCompatibility51.a`
- `libswiftCompatibility56.a`, `libswiftCompatibilityConcurrency.a`
- `libswiftCompatibilityDynamicReplacements.a`, `libswiftCompatibilityPacks.a`

The tested Linux compiler is compatible with the SDK's textual Apple Swift
interfaces. Keep the compiler, SDK and support archive together when provisioning
another machine. The support archive used here is 61,440 bytes.

Use a scratch local linker obtained through `nix shell nixpkgs#llvmPackages_21.lld`;
verify `ld64.lld --version` reports 21.1.8. The tested store executable is
`/nix/store/q08c7w8vs651a0mw4zcmk0blgjdfsyja-lld-21.1.8/bin/ld64.lld`.
Preserve that Nix closure or explicitly pin the supplying nixpkgs revision for
reproduction; the package attribute alone follows the caller's nixpkgs revision.
The Swift release's bundled LLD 17 cannot link this macOS target.

## Local layout

Use this layout beneath a persistent toolchain input directory:

```text
toolchain/usr/bin/swiftc
toolchain/usr/bin/clang
toolchain/usr/lib/swift/{shims,clang,apinotes,host,macosx,swiftToCxx}
MacOSX26.2.sdk/SDKSettings.json
darwin-resource/{shims,clang,apinotes,host,macosx,swiftToCxx}
module-cache-darwin/
```

Extract the Swift archive into `toolchain` with one leading directory removed.
Extract the SDK into `MacOSX26.2.sdk` and the support files into
`toolchain/usr/lib/swift/macosx`. Each entry under `darwin-resource` is a relative
symlink to `../toolchain/usr/lib/swift/<entry>`.

The curated resource directory is required: the ordinary Linux resource root
contains Linux Dispatch/CoreFoundation module maps that conflict with the Darwin
SDK module maps. Do not link `dispatch`, `CoreFoundation`, `_FoundationCShims` or
`linux` into `darwin-resource`.

## Build interface

The shared `tools/darwin-swiftc` wrapper and provider recipes accept these
environment variables. Paths below are paths inside the build container:

```text
ORIEL_SWIFTC=/work/toolchain/usr/bin/swiftc
ORIEL_SWIFT_CLANG=/work/toolchain/usr/bin/clang
ORIEL_DARWIN_SDK=/work/MacOSX26.2.sdk
ORIEL_SWIFT_RESOURCE_DIR=/work/darwin-resource
ORIEL_SWIFT_MODULE_CACHE=/work/module-cache-darwin
ORIEL_DARWIN_LINKER=/nix/store/q08c7w8vs651a0mw4zcmk0blgjdfsyja-lld-21.1.8/bin/ld64.lld
ORIEL_SWIFT_TARGET=x86_64-apple-macosx14.0
ORIEL_SWIFT_MODE=build
```

`build` produces provider libraries. `build-tests` also compiles Mach-O fixtures.
Neither mode executes the resulting binaries on Linux. `verify` is reserved for
native macOS execution; Darling verification is an explicit runtime operation.

Use a cached rootless Ubuntu 24.04 image containing the Swift compiler's host
dependencies. The proven images are `localhost/oriel-darling-build:latest` and
`ghcr.io/catthehacker/ubuntu:act-24.04`. Plain `ubuntu:24.04` lacks
`libncurses.so.6`. Mount the input directory at `/work`, the source repository
separately, and `/nix/store` read only. Limit memory and memory plus swap to 8 GiB.

The wrapper's essential Swift flags are:

```text
-target x86_64-apple-macosx14.0
-sdk /work/MacOSX26.2.sdk
-resource-dir /work/darwin-resource
-module-cache-path /work/module-cache-darwin
```

Link passes additionally require:

```text
-use-ld=<absolute ld64.lld executable>
-Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker 26.2
```

The canonical `macosx14.0` spelling and explicit platform version were both
required by the tested Linux driver/linker combination. Set a provider's desired
install name explicitly where needed, for example
`-Xlinker -install_name -Xlinker @rpath/libOrielCoreSpotlightRuntime.dylib`.

For a C fixture linked with the bundled Linux Clang, use
`-target x86_64-apple-macosx14.0 -isysroot <SDK>` and
`-fuse-ld=<ld64.lld> -Wl,-platform_version,macos,14.0,26.2`.

## Runnable evidence

The Linux compiler emitted `libOrielCrossFrameworks.dylib`, importing Foundation,
Dispatch and ObjectiveC with genuine Swift metadata and an NSObject subclass.
Linux Clang emitted `LoadProbe`, which loads the dylib and calls its exported
probe in Darling. The probe checks synthesized Equatable, String/Date storage,
Objective-C selector dispatch and `DispatchQueue.sync`.

Darling printed
`LINUX CROSS DARWIN METADATA FOUNDATION OBJC DISPATCH LOAD PASS`
and exited zero. This used the current compatibility provider set and flat
namespace configuration; it proves this toolchain can produce working Darwin
Swift code in the existing runtime, rather than complete SDK implementation.

Evidence artifacts remain under `/tmp/oriel-session-linux-swift-toolchain`:
`Frameworks.swift`, `LoadProbe.c`, `libOrielCrossFrameworks.dylib`, `LoadProbe`,
`run-probe.sh`, successful compile/link logs and `SHA256SUMS`. The dylib SHA256 is
`c63d82b6f9a43b2b8215b9c52ae8aebc3ffa6ef9af8c16bd61ff6abe67481d18`.
The runtime log is the owned Darling prefix's `linux-toolchain-load.log`.
