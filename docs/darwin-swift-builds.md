# Darwin Swift builds on Linux and macOS

tools/build-swiftui-runtime uses tools/lib/darwin-swift-build. tools/darwin-swiftc exposes the same compiler configuration for framework CMake targets. Builds do not provision SDKs, download compilers or deploy libraries.

Modes use POMLET_SWIFT_MODE: build emits libraries and their required module interfaces; build-tests also compiles owned/SDK fixtures; verify compiles and executes native checks. Linux defaults to build and rejects verify because Mach-O executables cannot run directly on the Linux host. macOS defaults to verify, preserving existing checks. Darling deployment and executable verification remain separate, with real PASS markers required.

Linux inputs are explicit executable/directory paths: POMLET_SWIFTC, POMLET_DARWIN_SDK, POMLET_SWIFT_RESOURCE_DIR and POMLET_DARWIN_LINKER. POMLET_SWIFT_CLANG optionally selects the C compiler; otherwise it is alongside Swift. POMLET_SWIFT_MODULE_CACHE optionally isolates Darwin module caches. macOS resolves default Swift/clang/SDK paths through xcrun. Missing inputs are reported before compilation.

The proven Linux setup uses official Linux Swift 6.2.4 in the cached Ubuntu build container, a selectively transferred genuine MacOSX 26.2 SDK, and curated Darwin Swift resources containing common shims/clang/apinotes/host/macosx/swiftToCxx without Linux Foundation/Dispatch modules. Mixing Linux Dispatch modulemaps with the SDK causes a module collision. The Swift driver uses canonical target x86_64-apple-macosx14.0, -sdk, -resource-dir and an optional -module-cache-path. C compilation uses the same target and SDK sysroot.

Linked outputs use ld64.lld 21.1.8 (the bundled lld 17 rejects this macOS SDK), -use-ld and explicit -platform_version macOS 14.0 / SDK 26.2. SDK version is read from SDKSettings.json, with optional POMLET_DARWIN_SDK_VERSION override. POMLET_SWIFT_TARGET can select a canonical macosx triple; its version supplies the default deployment target. The deployment version can explicitly use POMLET_MACOS_DEPLOYMENT_TARGET. Existing @rpath library IDs are set at link time.

SwiftUI's module search path contains only its own interface, so unrelated owned framework modules in the output directory cannot shadow SDK imports.

Provisioning is a separate step. Use the pinned toolchain/SDK-input setup to obtain paths, then execute builds in the existing rootless Podman build container capped with --memory=8g --memory-swap=8g. Mount the SDK/resource/toolchain inputs and linker store read-only where practical; use scratch output/module-cache directories. No macOS binaries are executed on the Linux host.

Actual proof: Linux Swift emitted and linked genuine Mach-O metadata and Foundation/Dispatch/Objective-C libraries; Darling loaded and invoked the latter. The SwiftUI recipe linked on Linux. Unchanged Linux-built Network/StoreKit SDK and owned fixtures passed in Darling with the normal provider environment: queue delivery, cancellation, AsyncSequence, detached generic async failure handling, typed metadata, copy and ARC. Selected SwiftUI gates passed SDK alignment metadata and owned AnyView copy/retention/release checks. Native Network/StoreKit recipe compatibility checks pass. Real async verification required removal of generated overlay aliases shadowing genuine concurrency runtime exports; changing fixture assertions or omitting the historical Priority provider was unnecessary.

See [Linux toolchain setup](linux-darwin-swift-toolchain.md) for pinned inputs and the resource directory layout.
