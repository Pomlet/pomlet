# Dirty bitmap focus before ancestor masks

Ordinary NSView display scopes its effective dirty rectangle around the existing public lockFocus call. The inherited focus implementation consumes that scope before callbacks and applies the rectangle before constructing ancestor masks, after setUpGState. Both focus methods must be inherited unchanged. The context must be bitmap-backed and nonprinting, with finite, nonzero diagonal device transform and finite projected rectangle endpoints. Other cases retain the original clipping order.

Only an axis-aligned rectangle's hard viewport is intersected early. The existing post-focus clip remains; its viewport intersection is idempotent. Rotated/sheared paths are excluded because duplicating antialiased coverage could change pixels. Thread-local scope is restored in finally and consumed before reentrant callbacks. Rendered groups retain their expanded full-subtree region.

## Verification

The genuine Apple SDK client `tests/appkit/MaskDisplayPass.m` fails without early clipping because the mask callback sees the whole bitmap rather than the small dirty rectangle. The corrected provider passes narrow/wider/fractional dirty-region byte comparisons against independently cropped full renders, self and ancestor masks, elliptical path clipping, direct/default/custom/private focus, reentrant callbacks, rotation/shear fallbacks, nil masks, group scope and the prior display-pass lifetime controls. The fixture uses owned bitmap window services and creates no native test window.

Both x86_64 and i386 retain identical export names/flags, existing import flags and dependencies. CGContextGetUserSpaceToDeviceSpaceTransform is the only new import and is exercised by the runtime control.

Masking only the dirty region matters for cost: with an 8×6 dirty region, five redraws of a 525×966 focus took about 0.15 s with whole-bitmap masks and about 0.001 s with early clipping. This covers small-region masked drawing, not whole-window resize or overall idle CPU.

## Limits

Printing/vector paths are unoptimized fallbacks, not additional acceptance claims. This change does not address temporary black regions during window redraw or idle CPU use from animated content.
