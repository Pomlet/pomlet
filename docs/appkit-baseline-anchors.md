# Baseline anchors

NSView first/last baseline anchors create real owned NSLayoutConstraints using
attributes12/11. The existing limited frame solver now handles baseline equalities,
constants, priority and both container flip directions. Other edge behavior and
unsupported general linear/inequality solving are unchanged.

Plain NSView baseline offsets and its legacy offset default to zero. A custom
first/last offset override participates in layout; the legacy default remains
independent. NSTextField offsets use its current cell attributed text through the
same NSTextStorage/layout-manager/container engine used for drawing, with cell
insets. This handles attributed first-run fonts that differ from the field font.
An empty value uses a space solely for measuring the current font, never display.
Font/value/bezel/border changes invalidate intrinsic layout.

Previously invalidateIntrinsicContentSize only marked constraint-update flags,
which layoutSubtreeIfNeeded did not consume. A changed custom offset consequently
left the old frame in place. It now also marks self and superview for layout.

The public SDK fixture runs without NSApplication, windows, focus or input:

```nu
./tools/build-baseline-anchor-test /tmp/baseline-anchors
```

Native offscreen and private Darling SDK runs pass custom first/last equalities,
constant5 in both flip modes, changed offsets, priority, default/legacy independence,
and real text glyph-baseline alignment through font/attributed-font/style changes.
The baseline runtime fails because firstBaselineAnchor is absent; the initial
candidate exposed the separate intrinsic-invalidation failure before its fix.

Typography remains an existing compatibility limit. Native Helvetica12/24 uses
first offsets11/23 and last3/6; the substituted Darling font/layout metrics differ.
Native bezel inset4 also differs from the existing cell inset3. These getters use
actual Darling drawing geometry rather than invented corrections. This patch does
not fix general font precision, alignment-rectangle transforms or the existing
unflipped non-baseline edge-constant behavior.
