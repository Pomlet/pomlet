# Measurement traversals

Owned text and collection controllers reuse measurements within one synchronous
`HostedControllerMount.measure` traversal. The outer return releases the cache.
Arbitrary representable callbacks are not directly cached. Text still uses its
configured font, attributed value and glyph layout; collection proposals and
reported dimensions remain unchanged.

Keys contain controller identity and the exact optional width/height bit patterns.
Unspecified, zero and infinite proposals remain distinct. Cache entries do not
retain controllers. Initial mount updates, later updates and dismantling invalidate
the active traversal. A revision check prevents an in-flight measurement from
inserting a stale result after a reentrant update.

The cache stores at most 16,384 entries. Existing hits remain available at the cap;
new keys are measured normally without storing their results. There is no
persistent cache, substitute size or omitted measurement.

## Evidence

The owned regression measures a real representable beneath nested stacks. At depth 7,
horizontal leaf callbacks fell from 255 to 7 for 3 distinct proposals; alternating
stack callbacks fell from 465 to 21 for 9 distinct proposals. Construction callbacks
fell from 1112 to 232 and 1888 to 606 respectively. Reported sizes stayed 20×17.

The regression also checks real text metrics, wrapping, zero/infinite proposals,
updates within a traversal, fresh later traversals, font/environment changes,
reentrant invalidation, uncached direct callbacks and controller teardown.

A genuine SDK binary preserves the same NSView while changing its frame from 20×17
to 20×29 through eight alternating stacks. It passes in Darling and on native
macOS. Native used 3 callbacks; Darling used 1440
including construction and updating. The change removes exponential repeated
proposals; construction still differs from native SwiftUI.

## Build

With the existing Darwin compiler/SDK configuration, compile the fixtures using
Nushell:

```nu
with-env { POMLET_SWIFT_MODE: "build-tests" } { ./tools/build-swiftui-runtime OUTPUT }
```

The builder emits `MeasurementTraversal-test` and
`MeasurementTraversal-sdk-test`. The owned fixture alone uses
`-Xfrontend -disable-access-control`; the production provider and SDK fixture do
not. Run Mach-O artifacts in the configured Darling environment. Native `verify`
mode runs the owned fixture on macOS.
