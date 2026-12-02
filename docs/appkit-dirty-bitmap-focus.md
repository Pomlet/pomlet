# Dirty bitmap focus before ancestor masks

Ordinary NSView display scopes its effective dirty rectangle around the existing public lockFocus call. The inherited focus implementation consumes that scope before callbacks and applies the rectangle before constructing ancestor masks, after setUpGState. Both focus methods must be inherited unchanged. The context must be bitmap-backed and nonprinting, with finite, nonzero diagonal device transform and finite projected rectangle endpoints. Other cases retain the original clipping order.

Only an axis-aligned rectangle's hard viewport is intersected early. The existing post-focus clip remains; its viewport intersection is idempotent. Rotated/sheared paths are excluded because duplicating antialiased coverage could change pixels. Thread-local scope is restored in finally and consumed before reentrant callbacks. Rendered groups retain their expanded full-subtree region.

## Verification

The genuine Apple SDK MaskDisplayPass client fails on the previous provider because the mask callback sees the whole bitmap rather than the small dirty rectangle. The candidate passes narrow/wider/fractional dirty-region byte comparisons against independently cropped full renders, self and ancestor masks, elliptical path clipping, direct/default/custom/private focus, reentrant callbacks, rotation/shear fallbacks, nil masks, group scope and the prior display-pass lifetime controls. The fixture uses owned bitmap window services and creates no native test window.

A frozen two-core offline Debug build rebuilt only NSView.m. An unchanged baseline relink first reproduced the active AppKit provider byte for byte. Both x86_64 and i386 retain identical export names/flags, existing import flags and dependencies. CGContextGetUserSpaceToDeviceSpaceTransform is the only new import and was exercised by the runtime control.

One paired five-redraw benchmark with an 8×6 dirty region measured 525×966 focus at 0.154342 seconds before / 0.001115 after, and 981×966 at 0.423260 before / 0.001607 after. Its optional benchmark harness is retained in session scratch, rather than adding another canonical fixture. These measurements cover small-region masked drawing, not whole-window resize or overall Word CPU.

## Application evidence and limits

Word 16.113.4 launched with the private candidate in the pomlet workspace. Its document and dialog survived a targeted tiled resize and restoration without workspace/floating changes. The dialog still went temporarily black during redraw and later repainted. A three-second idle sample still measured approximately 98% of one core on the main thread. Animated Timeline shape/image/button updates remain; no application-level idle CPU or resize-latency fix is claimed.

Production/provider recipes, exact ABI/object audit, SDK logs, benchmark logs, CPU sample and window captures are retained under `/tmp/pomlet-session-redraw807/dirty-focus` and its parent directory. Printing/vector paths are unoptimized fallbacks, not additional acceptance claims. The candidate uses a private framework override and is not a global installation.
