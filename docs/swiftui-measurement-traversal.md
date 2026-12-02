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
to 20×29 through eight alternating stacks. It passed in Darling against the
production provider and on native macOS. Native used 3 callbacks; Darling used 1440
including construction and updating. The change removes exponential repeated
proposals; construction still differs from native SwiftUI.

## Build and source identity

With the existing Darwin compiler/SDK configuration, compile the fixtures using
Nushell:

```nu
with-env { POMLET_SWIFT_MODE: "build-tests" } { ./tools/build-swiftui-runtime /tmp/pomlet-measurement-build/libPomletSwiftUIRuntime.dylib }
```

The builder emits `MeasurementTraversal-test` and
`MeasurementTraversal-sdk-test`. The owned fixture alone uses
`-Xfrontend -disable-access-control`; the production provider and SDK fixture do
not. Run Mach-O artifacts in the configured Darling environment. Native `verify`
mode runs the owned fixture on macOS.

The production baseline source SHA256 was
`f7009959391ea61abc5148db2e5fc377776f340ced843242c80c7fe0c0556a17`, matching
installed provider `67210601d26a738b7ae05008a91be77103a0d6a0c1e0816b4aadd3d7f7ae1444`.
That baseline already contained unrelated working changes. The scoped cache delta
produced source `a48a0eaec632239e8265a049b3d5f68fd01454cd2f4a778d6e0073b4eae3f640`
and provider `77573e1d7bdf4be5de7b1b29ac6026f1c9d6ced71a37ad8195b9762f5dedba79`.
All 3795 production exports were preserved. Independently, clean HEAD 2e7480a2 plus
only the cache hunks passed Linux type checking with production module/evolution
flags and no private-access override. Existing working changes remain outside the
feature commit.
