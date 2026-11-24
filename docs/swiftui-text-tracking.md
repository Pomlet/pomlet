# SwiftUI text tracking storage

`Text.tracking(_:)` copies the text and appends the existing `.tracking` modifier.
It emits the genuine `$s7SwiftUI4TextV8trackingyAC12CoreGraphics7CGFloatVF`
function and preserves the frozen 32-byte `Text` layout and its ownership.

Word's secondary button label constructs `Text.font(...).tracking(...).foregroundColor(...)`.
The former C stub returned stale register values in place of the text's storage
and modifier-array fields, which the caller subsequently released as heap objects.
The genuine method initializes and retains every returned field. No button
constructor change is involved.

Owned and SDK fixtures verify layout, copied and chained modifier values,
positive/negative/zero/NaN spacing, button label mounting, retained font-provider
ownership after the original text scope ends, and cleanup.

Native text rendering now resolves the stored tracking value and supplies a
font/color/kern attributed string to NSTextField. The final modifier wins;
finite nonzero values add visible spacing, while zero and missing values retain
the plain text path. Updates clear previous spacing, preserve font and color,
and retain the mounted field. This requires Cocotron's attributed-spacing and
Onyx2D explicit-advance changes.

The additional owned renderer fixture verifies the actual field attributes,
positive and negative measured widths, chained zero reset, font/color retention,
and child identity across updates. The backend SDK fixture separately checks
real glyph pixels, selection, mixed attributed runs, and variable-width wrapping.
The renderer still leaves kerning and baseline modifiers pending. Existing
FreeType natural pair-kerning differences also remain; absolute native glyph
metrics are not claimed to match.

Native text updates resolve the final font, color, and tracking before writing
field properties. Equal native string, font, color, and attributed values avoid
redundant setters. Changed values still mark the field for drawing; returning
to plain text removes previous tracking attributes. Comparisons read the actual
field values, so an external mutation is restored on the next update.

`tests/swiftui-sdk/NativeTextIdle.swift` is a windowless SDK-client control run
in Darling. It checks field identity and drawing invalidation for unchanged and
changed plain/tracked text, attribute resets, and external field mutations.
The original provider fails the unchanged-plain-text case; the candidate passes
all controls. This is Darling runtime evidence, not a native Mac parity result.
The effect on Word's total CPU use requires a separate live measurement; this
change does not establish that timeline or progress animation costs are fixed.
