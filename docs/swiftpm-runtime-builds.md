# SwiftPM debug builds

AppIntents contains a SwiftPM package for SwiftUI's owned tests. Build product
`PomletSwiftUIRuntime`; its target remains `SwiftUI`, preserving public Swift type
and metadata names. No remote package dependency is required.
`tools/build-swiftui-runtime` uses this package graph.

The OSLog C module is an internal import: public interfaces expose
Swift/SDK types rather than private C module dependencies. The OSLog system module
references its existing header. The SDK ABI fixtures stay outside these packages
and their build/module search directories so they continue importing Apple SDK
SwiftUI rather than the implementation.

The implementation is grouped by responsibility under AppIntents/src/SwiftUI.
The module name and public frozen layouts remain unchanged. Shared implementation
helpers are internal; local implementation members retain private access.

## Linux cross-build

`tools/build-swiftui-runtime` cross-builds with Linux Swift 6.2.4, the macOS 26.2
SDK, separate Darwin Swift resources and a Darwin-capable ld64; see
[Darwin Swift builds](darwin-swift-builds.md) for the inputs and
[Linux toolchain setup](linux-darwin-swift-toolchain.md) for their layout. The
package's macOS 14 platform declaration does not itself select that cross
toolchain. Debug is the default; SwiftPM supplies `-Onone`, `-DDEBUG`, debug
symbols and testability.

SwiftUI uses normal Debug per-file incremental compilation. A private empty
`SwiftUICore` package target satisfies the pinned AppKit SDK's unused transitive
import, keeping Apple's competing SwiftUI implementations outside our compiler
context. It has no product or runtime API and must not be installed as a framework
or put on genuine SDK clients' import paths. The macOS26.2 AppKit interface imports
SwiftUICore without referring to its declarations; changing SDK versions requires
reviewing that assumption again. Original SDK files are unchanged.

An unchanged rerun compiles nothing. A function-body edit recompiles only its
file; a public frozen layout change rebuilds the files that depend on it. Neither
rebuilds Foundation. Production settings keep the baseline SwiftUI and Foundation
exports and flags and add no SwiftUICore runtime dependency.

Release must be selected explicitly (`swift build -c release`, or
`POMLET_SWIFT_CONFIGURATION=release`); no `-Onone` override is applied to that
configuration.

## Interface boundary and required checks

Foundation textual interface verification remains enabled. SwiftUI alone disables
emitted textual interface verification: SDK AppKit imports SwiftUICore, whose
`@_originallyDefinedIn(module: "SwiftUI")` shape aliases reuse the exact opaque
inset keys emitted by this implementation but constrain SwiftUICore protocols.
The pinned reparser rejects those aliases as conforming to our different
`SwiftUI.InsettableShape`. Public opaque return types and descriptor names remain
unchanged. This configuration supports pinned binary-module validation; it does
not establish a portable SwiftUI textual interface.

SwiftUI keeps joined module emission rather than the pinned compiler's separate
skipped-body module job.

Before replacing a verified provider, compare the complete export names/flags
against the existing SwiftUI baseline, verify dynamic
rather than embedded dependency linkage, and run unchanged genuine SDK controls.
Debug testability adds internal exports; baseline public exports and their flags
must remain intact.
For the incremental graph, a second identical build must invoke no compile/link
jobs. A SwiftUI-only change must leave the dependency untouched; C header or
Foundation source changes must rebuild that dependency and affected consumer.
The canonical source layout and these no-op/invalidation gates are separate from
compiler-configuration experiments on copied scratch sources.

## Normal provider and fixture commands

`tools/build-swiftui-runtime` defaults to building the Debug package product once, reusing SwiftPM outputs.
`POMLET_SWIFT_CONFIGURATION=release` explicitly selects Release.
`POMLET_SWIFT_SCRATCH_PATH` chooses the native package cache.

`POMLET_SWIFT_MODE=build-tests` explicitly builds all fixtures; `verify` additionally
runs them on macOS. Trailing native product names select controls in any mode:

```nu
tools/build-swiftui-runtime debbuild/compat/libPomletSwiftUIRuntime.dylib ShapeIdleMaskRevision-test Timeline-test RoundedRectangle-sdk-test
```

Owned executable targets are declared by two concise filename registries in
`tests/Package.swift`, covering owned-only and shared controls. Add new owned or
shared fixtures to the corresponding registry; changing the manifest invalidates
native build planning. Building all owned controls uses one package invocation;
selected products use native product filtering. Existing manifest, graph and
compiler caches remain enabled.
Each target imports the implementation with `@testable import SwiftUI`. Its
separate Debug cache builds a reusable test-only provider with the supported
`-enable-private-imports` option; existing intentional private-access exceptions
remain fixture settings. Linux cross-builds disable SwiftPM's macOS executable
get-task-allow signing step with its native option. These flags do not apply to
the production provider or genuine SDK clients.

Owned executables and their test provider pair are copied to `owned-tests/` next
to the normal provider outputs. `POMLET_SWIFT_OWNED_SCRATCH_PATH` optionally selects
their cache; by default it is an `owned-tests` directory below the provider cache.
Never insert a production SwiftUI provider when running these private controls.
The production provider artifacts keep their normal flags and output paths.

Shared assertions live once in `tests/swiftui-shared`; their conditional import
selects the owned test module or Apple SDK SwiftUI. SDK controls still compile
directly without owned module search paths and receive `POMLET_SWIFTUI_SDK`.
Selected private/public owned controls and the shared SDK control are separate
runtime checks, not a claim that all fixtures or applications work. No coverage
instrumentation is enabled.
