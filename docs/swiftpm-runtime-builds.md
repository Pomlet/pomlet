# SwiftPM debug builds

The FoundationAttributed and AppIntents directories contain separate SwiftPM
packages. Build product `OrielSwiftUIRuntime` in AppIntents; its target remains
`SwiftUI`, preserving public Swift type and metadata names. It depends on the
external dynamic product `OrielFoundationAttributed`, whose package also builds
the existing C reflection source as `ReflectionC`. No remote package dependency is required. The provider entrypoints in `tools/`
use this package graph; their output arguments remain supported.

The reflection and OSLog C modules are internal imports: public interfaces expose
Swift/SDK types rather than private C module dependencies. The OSLog system module
references its existing header. The SDK ABI fixtures stay outside these packages
and their build/module search directories so they continue importing Apple SDK
SwiftUI rather than the implementation.

The implementation is grouped by responsibility under AppIntents/src/SwiftUI.
The module name and public frozen layouts remain unchanged. Shared implementation
helpers are internal; local implementation members retain private access.

## Pinned Linux cross-build

The toolchain named context supplies Linux Swift6.2.4, macOS26.2 SDK and separate
Darwin Swift resources. The base image supplies native Darwin libtool; a separate
named context supplies the verified Darwin-capable ld64. The package's macOS14
platform declaration does not itself select that cross toolchain. In that image,
testing defaults to Debug; SwiftPM supplies `-Onone`, `-DDEBUG`, debug symbols
and testability. The SDK and resource flags remain explicit:

```nu
with-env { LIBTOOL: "/usr/bin/llvm-libtool-darwin-18" } {
    /toolchain/toolchain/usr/bin/swift-build --package-path /src/src/frameworks/AppIntents --product OrielSwiftUIRuntime --scratch-path /cache/providers --jobs 2 -c debug --disable-index-store --sdk /toolchain/MacOSX26.2.sdk --triple x86_64-apple-macosx14.0 -Xswiftc -resource-dir -Xswiftc /toolchain/darwin-resource -Xswiftc -use-ld=/opt/oriel-toolchain/ld64.lld -Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker 26.2
}
```

SwiftUI uses normal Debug per-file incremental compilation. A private empty
`SwiftUICore` package target satisfies the pinned AppKit SDK's unused transitive
import, keeping Apple's competing SwiftUI implementations outside our compiler
context. It has no product or runtime API and must not be installed as a framework
or put on genuine SDK clients' import paths. The macOS26.2 AppKit interface imports
SwiftUICore without referring to its declarations; changing SDK versions requires
reviewing that assumption again. Original SDK files are unchanged.

FoundationAttributed retains joined whole-module compilation for its separate
renamed-type deserialization issue. Its `-num-threads 2` setting emits the objects
required by the Debug plan without enabling runtime optimization. The index store
remains disabled. SwiftUI keeps joined module emission rather than the pinned
compiler's separate skipped-body module job.

On the constrained two-core/3GiB builder, a forced unchanged package run took
0.34 seconds and compiled nothing. An equivalent body edit in Animation.swift
took 2.25 seconds: only its object changed, with all other 22 objects reused. A
public frozen layout change rebuilt the affected dependent files (6.59 seconds).
Foundation was reused. Final production settings build successfully, preserve
all 4,675 SwiftUI and 1,834 Foundation exports/flags, introduce no SwiftUICore
runtime dependency, and pass six unchanged genuine SDK controls in Darling.
These checks do not establish a usable Word window or complete application support.

Release must be selected explicitly (`swift build -c release`, or container build
argument `ORIEL_SWIFT_CONFIGURATION=release`); no `-Onone` override is applied to
that configuration.

A rootless container build can use a locked named `RUN --mount=type=cache` at
`/cache/providers`, with ownership matching the image user. The current image uses
UID/GID1111. Compiler/SDK inputs stay in the pinned immutable image/named context;
source changes rerun SwiftPM against the persisted dependency graph. Use separate
cache namespaces for a different compiler/SDK image and for genuine SDK clients.
No host build directory bind mount or complete image rebuild is required for
each Swift source change.

## Interface boundary and required checks

Foundation textual interface verification remains enabled. SwiftUI alone disables
emitted textual interface verification: SDK AppKit imports SwiftUICore, whose
`@_originallyDefinedIn(module: "SwiftUI")` shape aliases reuse the exact opaque
inset keys emitted by this implementation but constrain SwiftUICore protocols.
The pinned reparser rejects those aliases as conforming to our different
`SwiftUI.InsettableShape`. Public opaque return types and descriptor names remain
unchanged. This configuration supports pinned binary-module validation; it does
not establish a portable SwiftUI textual interface.

Before replacing a verified provider, compare the complete export names/flags
against the existing SwiftUI and FoundationAttributed baselines, verify dynamic
rather than embedded dependency linkage, and run unchanged genuine SDK controls.
Debug testability adds internal exports; baseline public exports and their flags
must remain intact.
For the incremental graph, a second identical build must invoke no compile/link
jobs. A SwiftUI-only change must leave the dependency untouched; C header or
Foundation source changes must rebuild that dependency and affected consumer.
The canonical source layout and these no-op/invalidation gates are separate from
compiler-configuration experiments on copied scratch sources.

## Rootless cached container build

`tools/containers/SwiftUI.Containerfile` uses the repository root as its source
context and copies only these packages, their source/header inputs and modulemap.
The toolchain and linker are named read-only inputs; no compiler or SDK binary is
committed. The provisioned toolchain context contains `toolchain/`,
`MacOSX26.2.sdk/`, and `darwin-resource/`; the linker context contains the verified
Darwin-capable `ld64.lld`. Its Nix runtime must be available read-only during RUN.

For the current session's provisioned inputs, from the repository root:

```nu
podman build --pull=never --network=none --cpuset-cpus=0-1 --cpus=2 --memory=3g --memory-swap=3g --volume /nix/store:/nix/store:ro --build-context toolchain=/tmp/oriel-session-linux-swift-toolchain --build-context darwin-linker=/tmp/oriel-session-build-speed796/linker --file tools/containers/SwiftUI.Containerfile --target artifacts --tag localhost/oriel-swiftpm-artifacts .
```

The base image is preinstalled; `--pull=never` and `--network=none` keep the build
offline. The linker path above is disposable session provisioning, not a new
repository dependency. Select a different `ORIEL_SWIFT_CACHE` build argument when
the immutable compiler/SDK image changes. For a real incremental no-op check,
repeat with `--build-arg ORIEL_BUILD_CHECK=second` so RUN executes SwiftPM again
while its locked cache remains; image-layer reuse alone is not that proof.

The `artifacts` stage contains only two dylibs and is not a runnable image. They
can be copied from a stopped container without executing it:

```nu
let artifact = (podman create localhost/oriel-swiftpm-artifacts /bin/true | str trim)
mkdir debbuild/compat
podman cp $"($artifact):/oriel-artifacts/." debbuild/compat
podman rm $artifact
```

Do not start that artifact container. Extraction is separate from installation;
these commands do not replace canonical providers or launch the application.
The Containerfile passed a forced no-op rerun (SwiftPM: 0.30 seconds). Unchanged
SDK controls also passed against the providers built from this source layout.

## Normal provider and fixture commands

`tools/build-swiftui-runtime` and `tools/build-foundation-attributed-runtime`
default to building the Debug package product once, reusing SwiftPM outputs.
`ORIEL_SWIFT_CONFIGURATION=release` explicitly selects Release.
`ORIEL_SWIFT_SCRATCH_PATH` chooses the native package cache; the container recipe
sets it to its named cache mount. Its build uses the same normal entrypoint.

`ORIEL_SWIFT_MODE=build-tests` explicitly builds all fixtures; `verify` additionally
runs them on macOS. Trailing native product names select controls in any mode:

```nu
tools/build-swiftui-runtime debbuild/compat/libOrielSwiftUIRuntime.dylib ShapeIdleMaskRevision-test Timeline-test RoundedRectangle-sdk-test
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
to the normal provider outputs. `ORIEL_SWIFT_OWNED_SCRATCH_PATH` optionally selects
their cache; by default it is an `owned-tests` directory below the provider cache.
Never insert a production SwiftUI provider when running these private controls.
The production provider artifacts keep their normal flags and output paths.

Shared assertions live once in `tests/swiftui-shared`; their conditional import
selects the owned test module or Apple SDK SwiftUI. SDK controls still compile
directly without owned module search paths and receive `ORIEL_SWIFTUI_SDK`.
Selected private/public owned controls and the shared SDK control are separate
runtime checks, not a claim that all fixtures or Word itself work. No coverage
instrumentation is enabled.
