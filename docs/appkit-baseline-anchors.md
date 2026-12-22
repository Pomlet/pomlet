# Baseline anchors

NSView first/last baseline anchors create real owned NSLayoutConstraints using
attributes 12/11. The existing limited frame solver handles baseline equalities,
constants, priority and both container flip directions. Other edge behavior and
unsupported general linear/inequality solving are unchanged.

Plain NSView baseline offsets and its legacy offset default to zero. A custom
first/last offset override participates in layout; the legacy default remains
independent. NSTextField offsets use its current cell attributed text through the
same NSTextStorage/layout-manager/container engine used for drawing, with cell
insets. This handles attributed first-run fonts that differ from the field font.
An empty value uses a space solely for measuring the current font, never display.
Font/value/bezel/border changes invalidate intrinsic layout.

invalidateIntrinsicContentSize also marks self and superview for layout.
Marking only constraint-update flags, which layoutSubtreeIfNeeded does not
consume, left the old frame in place after a custom offset changed.

The public SDK fixture `tests/appkit/BaselineAnchors.m` runs without
NSApplication, windows, focus or input:

```nu
./tools/build-baseline-anchor-test OUTPUT_DIRECTORY
```

Native offscreen and Darling SDK runs pass custom first/last equalities,
constant 5 in both flip modes, changed offsets, priority, default/legacy
independence, and real text glyph-baseline alignment through
font/attributed-font/style changes. A provider without firstBaselineAnchor fails,
as does one without the intrinsic-invalidation fix.

Typography remains an existing compatibility limit. Native Helvetica 12/24 uses
first offsets 11/23 and last 3/6; the substituted Darling font/layout metrics
differ. Native bezel inset 4 also differs from the existing cell inset 3. These
getters use actual Darling drawing geometry rather than invented corrections.
General font precision, alignment-rectangle transforms and the existing
unflipped non-baseline edge-constant behavior are not fixed.
