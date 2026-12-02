# Current transforms during NSView resize callbacks

`NSView.setFrame:` updates the frame and bounds, then invalidates the view's
transform caches before layout and autoresizing callbacks. The coordinate
formulas and callback order are unchanged. A callback that converts its parent's
current bounds must see its current geometry, including a changed flipped
height. Context frame conversion therefore also uses current ancestor caches.

The SDK fixture warms a flipped parent's and its child's window-coordinate
caches at height 480, then resizes the parent to 855. Native AppKit keeps the
parent's window origin at y55 in all four callback stages. The baseline Darling
implementation instead reports y−320 at the first callback: the exact 375-point
height difference remains in its cached flip transform.

The candidate matches native in 14 callback checks, including one child callback
that recursively resizes the parent to 900. Normal child autoresizing and the
latest nested frames are preserved. With `POMLET_OWNED`, the same fixture reads
the real child CALayerContext frame using Objective-C ivar offsets, confirming
(0,55,400,855) and (0,55,400,900). No KVC struct boxing or observer-induced
coordinate conversions are used for that stored-frame read.

Compile the Objective-C SDK fixture normally for the native control, or define
`POMLET_OWNED` for the extra Darling internal-context assertions. The window is
never ordered onto a user display. Word's actual drawable placement is verified
separately after deployment; passing this fixture does not establish usable
document text rendering.
