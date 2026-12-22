# FreeType text in transparency layers

The glyph renderer now selects the top active transparency layer's surface,
matching the ordinary edge-fill renderer. It locks, reads, writes and unlocks
that surface. With no active layer it retains the existing base-surface path.
Layer dimensions and device-coordinate origins are unchanged.

Before the fix, drawing text inside a group immediately changed the parent
bitmap; completing an opaque white group then erased that text. The untouched
native SDK probe proves the expected behavior: parent bytes stay unchanged until
composition, then glyph ink survives.

The regression checks one and two nested groups, sequential groups, and outer
alpha 0.5 applied exactly once. Native output matches the direct control exactly;
Darling differs by at most one byte value, within the asserted rounding bound.
The unchanged hosted symbol/text/rectangle/shadow composite also passes all
red, green, blue and opaque black pixel checks together with the separate AppKit
flipped-context fix.

Build the SDK fixture with the configured Darwin Swift compiler on Linux or macOS:

    tools/darwin-swiftc -parse-as-library tests/appkit/TextTransparencyLayer.swift -o TextTransparencyLayer-sdk-test

Run under Darling with the rebuilt Onyx2D. AppKit flipped-context handling and
FreeType glyph reflection remain separate fixes; this change does not claim
those behaviors.

## Empty raster viewports

Glyph drawing is a no-op when either raster viewport dimension is nonpositive.
A transient zero-sized window surface produces a 0x0 transparency layer with
no compatible raster context; locking its surface previously crashed.
The geometry check happens before selecting or locking the layer surface.
It does not redirect drawing to the parent or change CGLayer allocation.

`tests/appkit/TextEmptyViewport.swift` checks balanced empty clipped groups,
unchanged pixels, and valid text drawing after restoring the same context.
It also checks 0x0, 0x20 and 20x0 bitmaps when accepted. Native macOS rejects
those bitmap allocations; Darling accepts them for its internal raster path.
Both implementations pass the balanced-group and recovery assertions.
Existing transparency-layer pixel and alpha regressions also pass.
