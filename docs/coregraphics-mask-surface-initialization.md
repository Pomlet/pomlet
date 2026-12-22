# Mask coverage surface initialization

A freshly allocated mask coverage surface uses `O2Surface.initWithBytes:NULL`, which creates zeroed `NSMutableData`. Its concrete Foundation implementation allocates with `calloc`. The mask clip code therefore no longer clears the same full surface a second time. Allocation checks, zero coverage outside sampled support, mask intersections, interpolation, sampling order, ownership, and clip replay remain unchanged.

Stack sampling showed the removed clear running through generic `memset_pattern4`, whose implementation calls `memmove` once per four bytes. This establishes avoidable work, not its fraction of total frame time. No end-to-end speedup is claimed.

## Verification

`tools/build-mask-surface-zero-tests OUTPUT_DIRECTORY` builds the owned Onyx surface control `tests/coregraphics/MaskSurfaceZero.m`. Set `POMLET_ONYX_RUNTIME` to the desired provider link input. Nine fresh allocations cover padding, small surfaces, and 1064x850; old allocations are dirtied before release and every byte of each new allocation must be zero. It is an internal component control, not a native AppKit comparison.

Both architecture slices preserve all export names and flags, imports, and dependencies.

The zero control and ten existing offscreen clients pass on the previous and current providers. Strict mask sampling, mask row (SDK and borrowed-reader) and mask span (SDK and borrowed-reader) outputs match byte for byte, including zero/outside support and transformed/nested clipping. Row and span callback-boundary assertions remain enabled. SourceIn coverage, named gray, alpha masks, clip restore, and rectangle-tail controls also pass. The existing public fixtures retain their earlier native evidence; this change adds no new native comparison. None of these gates opens a window.
