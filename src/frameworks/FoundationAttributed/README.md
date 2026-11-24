# Foundation attributed-string compatibility runtime

This independent Swift module supplies owned attributed strings to clients of the
modern Foundation ABI. It is built on macOS with the SDK compiler and tested in
Darling. It is not a replacement Foundation framework or a Linux CMake target.

## Source provenance

The seven `AttributedString*.swift`, `FoundationAttributes.swift`, and
`Conversion.swift` files were adapted from
[`swift-corelibs-foundation` commit ea1ea0bb416025a8cc5a282df03c2e8f12788e2d](https://github.com/swiftlang/swift-corelibs-foundation/tree/ea1ea0bb416025a8cc5a282df03c2e8f12788e2d/Sources/Foundation/AttributedString).
`Morphology.swift` comes from `Sources/Foundation/Morphology.swift` at the same
commit. The checked-out source is also available under
`src/external/corefoundation/submodules/swift-corelibs-foundation`.
The upstream Apache 2 license with Swift exception and per-file copyrights are
retained. `LICENSE` preserves the upstream terms; trailing whitespace is normalized.

The compatibility changes import Foundation dependencies, rename private storage
as `_OrielAttributedStorage` to avoid Objective-C class collisions, and add genuine
`@_originallyDefinedIn(module: "Foundation", macOS 12.0)` migration attributes to
public declarations and extensions. `SDKAdaptations.swift` supplies modern
protocol requirements and UTF views. `DisplayBridge.swift` contains a narrowly
scoped compatibility SPI for consumers; it avoids the compiler deserializing a
native Foundation inlinable body for a different compiler type with the same ABI
name. These are compiler-generated metadata and conformances, without aliases.

`OrielReflection.c`, its header and `Reflection.swift` replace unavailable private
`_forEachField` SPI with the Swift 6.2 runtime's field metadata APIs. Runtime
signatures and ownership match the published `swift-6.2-RELEASE` sources linked in
the shim. Field names are freed through the supplied callback; iteration preserves
short circuit behavior. The shim intentionally targets the tested 64-bit ABI.

## Build and tests

Run `tools/build-foundation-attributed-runtime` on macOS. Its optional argument is
the output dylib path, defaulting to `debbuild/compat/libOrielFoundationAttributed.dylib`.
It emits a sibling `OrielFoundationAttributed.swiftmodule`, executes the owned
Unicode/runs/COW/reflection regression, and compiles actual SDK regression clients.

Library and module emission are separate, with whole-module optimization. Swift
6.2.4 otherwise fails during SIL deserialization because SDK and migrated types
share Foundation manglings but have different compiler identities. The library's
install name is `@rpath/libOrielFoundationAttributed.dylib`; consumers must provide
a suitable loader-relative search path.

SDK probes must be run in Darling with this provider loaded before generated
compatibility stubs. The existing SwiftUI builder builds this dependency first,
links it with `@loader_path`, and emits the SwiftUI attributed-text SDK probe.
Do not count compilation alone as a successful binary ABI test.

## Verified behavior and remaining limits

Native Mac and actual SDK Darling tests verify Unicode indices/ranges, composed
characters, UTF views, run splitting, replacement, copy isolation, link attributes,
Morphology/InflectionRule ownership, custom keys/scopes, generic protocol witness
getters/subscripts/mutation and hashing. Darling SDK481, SwiftUI bridge482 and
custom witness484 passed against the provider. SwiftUI bridge482 also verified
Unicode display and unchanged native field identity during updates.

Raw protocol descriptors matched the actual SDK in flags, signature counts and
ordered requirements for AttributedStringKey, AttributeScope and
AttributedStringProtocol. The custom SDK witness test covers the getters whose
raw flags alone cannot distinguish their order.

This is adapted upstream functionality, not complete modern Foundation parity.
New attribute invalidation/run-boundary effects and macOS 14 morphology fields are
not implemented. Markdown, Accessibility/AppKit attribute scopes and some newer
private helpers remain absent. Existing Foundation Locale is a dependency and its
old Language shim has a separate ABI defect; these tests omit that broken shim.
The SwiftUI bridge retains the complete rich value, while its native renderer
currently displays characters; native per-run styling remains pending.
A passing probe or mapped Word window does not prove editing, saving or reopening.
