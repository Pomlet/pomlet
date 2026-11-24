# Axis-aligned FreeType glyph reflection

The renderer applies a FreeType outline Y reflection when the axis-aligned
text rendering matrix points toward increasing device Y. The ordinary upright
path uses the identity outline transform. Each draw sets its transform and
resets the shared font face before subsequent metric queries.

This retains the existing scaling and advance calculations. Rotation, shear,
and horizontal reflection remain outside this focused correction.

The SDK fixture draws asymmetric F glyphs at scales 1 and 1.5 with positive
and negative text Y and flipped/unflipped CTMs. It checks mirrored ink bounds
and silhouettes; native antialiasing differs at up to three thresholded edge
pixels, while the target differs at zero. A one-pixel bound allowance reflects
the native baseline antialiasing row. Byte-for-byte native reflection is not
claimed. Normal draws after reflected draws also test shared-face reset.

Build with the configured Darwin compiler:

    tools/darwin-swiftc -parse-as-library -import-objc-header tests/appkit/GlyphReflection.h tests/appkit/GlyphReflection.swift -o /tmp/GlyphReflection-sdk-test

With the separate AppKit focus-context correction, the complete mixed-view
fixture passes both supplied context flags, nonzero bounds, existing CTMs,
and caller-state restoration. The unchanged whole shadow composite also passes.
Nested transparency and empty viewport regressions remain green.
