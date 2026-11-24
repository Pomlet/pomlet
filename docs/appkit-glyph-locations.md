# Individual AppKit glyph locations

`locationForGlyphAtIndex:` now returns the selected glyph's visual position
within its line. Previously every glyph in an attributed fragment returned the
fragment origin. Positions include positive and negative `NSKernAttributeName`
spacing and respect the visual order of right-to-left runs.

The layout manager retains the full unpadded line origin separately from each
attributed fragment's raw origin. Public positions subtract that line origin.
The typesetter's three intermediate layout queries use the private raw-origin
API, so reordering fragments does not consume final visual glyph offsets.

Glyph and index buffers are allocated at their native 32-bit and NSUInteger
widths. Size overflow or allocation failure raises `NSMallocException` instead
of returning an incorrect position.

`tests/appkit/GlyphLocations.m` is an executable compiled against the native
macOS SDK. It checks eight cases: zero, positive and negative tracking, mixed
attributed runs, multiple lines, indented multiple lines, right-to-left text,
and mixed left-to-right/right-to-left text. LTR offsets are compared to actual
font metrics and each attributed run's tracking value. RTL checks compare
visual order; line checks require positions relative to the line baseline.
Native and Darling runs passed all eight cases. The real tracking bitmap and
selection fixture remains a separate rendering regression gate.

Positions follow the existing typesetter and font backend. Natural font-pair
kerning, fallback shaping and paragraph indentation rendering retain their
existing limitations; this API uses the glyphs and advances produced by that
backend.
