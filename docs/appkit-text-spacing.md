# Attributed text spacing

Cocotron consumes finite NSKernAttributeName values in text measurement,
line wrapping, drawing, and selection geometry. A shared helper reads the
attribute. Nonzero spacing adds an advance after every glyph, including the
last. Each attributed run uses its own value. Missing, zero, and nonfinite values
preserve the previous layout and drawing path.

Tracked text uses the font's explicit per-glyph advances consistently. This also
avoids the existing FreeType positionOfGlyph convention mismatch when excluding
a glyph at a line break. Tracked selection rectangles use exclusive range ends.
The draw helper checks allocation bounds and uses heap storage for advances.
Onyx2D's explicit-glyph-advance fix is a prerequisite for visible spacing.

The regression checks native and target relative widths for A, ABC, AV, To and
WiA; positive and negative spacing; adjacent runs with different values; actual
bitmap glyph positions; selection and selected drawing; and variable-width
wrapping with the terminal advance charged to the correct glyph. Fonts differ
between macOS and Darling, so the assertions compare spacing deltas and each
platform's own font metrics. The active FreeType font backend still lacks native
natural pair kerning, so absolute AV/To widths are not claimed to match macOS.

Build the untouched SDK fixture on a Mac:

    xcrun swiftc -parse-as-library -target x86_64-apple-macos14 tests/appkit/TrackingLayout.swift -o OUTPUT_DIRECTORY/TrackingLayout-sdk-test

Run on macOS and under Darling with rebuilt AppKit and Onyx2D. The test uses an
explicit RGBA bitmap context; it does not depend on NSImage caching or TIFF capture.
