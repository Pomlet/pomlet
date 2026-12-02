# Hosting root coordinates

NSHostingController uses a private NSView subclass whose isFlipped getter returns
true, matching the native public root-view contract. The existing root mounting,
measurement and update paths remain unchanged. No global graphics transform,
layer projection or popup-width clamp is introduced.

The native offscreen SDK fixture verifies the public getter, raw view-coordinate
row ordering and 24-point separation. It renders two owned NSViewRepresentable
markers into an explicit bitmap through public displayIgnoringOpacity and checks
opaque red and blue pixels at their native raw-buffer locations. A direct CG
control records raw row0 as logical top (blue rectangle at Y90) and row99 as
logical bottom (red at Y0), avoiding a second Y inversion during sampling.

`tools/build-hosting-root-flip-test OUTPUT` builds the public fixture. Native
control passes root=true, rows 28/52 and red/blue alpha255. The unchanged baseline creates a plain unflipped root and fails the public
root flag. The root candidate reports
native-identical root=true and rows 28/52 and passes the original strict bitmap
fixture after the independent symbol-ownership prerequisite. Before that
prerequisite, both old and new roots produced transparent Swift-filled pixels;
C NSRectFill and CG controls rendered correctly. Root orientation did not cause
that paint failure. The root candidate preserves all 3795 prior export names and
flags. Actual Word remains the application gate.

The earlier group modifier correction is independent and remains separately verified.

The owned Word773 popup snapshot retains its earlier 1064-pixel wrapper inside a
525-pixel root after the group correction. Root orientation alone is not evidence
that this minimum-width/measurement issue or licensing/save workflow is resolved.
No native GUI, desktop capture, pointer input or application-specific policy is
used in this fixture.

## Word774 checkpoint

The independently committed ownership and root-coordinate providers launched
Word16.113.26091740 on DISPLAY=:0 in the pomlet workspace. The owned document
continues displaying its upright paragraph; no uncaught exception was observed.
The marketing popup remains visibly clipped at its tiled525x966 size. This is
a verified API/bitmap correction, with no claimed complete Word layout or
editing/save/reopen success. Owned captures and the bounded current view tree
are preserved separately from the passing public SDK fixture results.

## Word774 minimum width and compositor check

A bounded read-only snapshot of the same live popup identifies the depth6
NativeFrameController policy as flexible, with minWidth1064 and minHeight810;
all ideal/maximum dimensions are nil. The interpretation is pinned to the
compiled policy discriminator and individual CGFloat? field getters, rather
than a presumed Swift enum layout. The depth7 width1064 is consistent with
that authored minimum, while the desktop had tiled the actual window to525.

Floating only this owned popup in the pomlet workspace and resizing it to
1064x850 gives content1064x827 and removes the negative269.5 child origin.
After asynchronous redraw, its headline and rounded blue card are centered
and unclipped. The first capture retained the old525-wide drawing and a black
new region; the subsequent capture repainted the full width. That transient
is not proof of a backing-resize defect. No provider or Word content changed
in this compositor check. The popup still lacks complete content, and document
editing, saving and reopening remain unproven.

The immutable geometry, exact policy fields, compositor state and owned-window
captures are in /tmp/pomlet-session-word774-root-layout. A separate public native
SDK comparison finds NSHostingController defaults to sizingOptions.standardBounds
(raw7), with fitting/intrinsic size1064x810 for this minimum-frame control.
Darling's empty default and missing public sizeThatFits(in:) are separate API
gaps; the compositor check does not prove that implementing them will resize
Word's enclosing scroll view or window automatically.
