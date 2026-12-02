# Mask coverage surface initialization

A freshly allocated mask coverage surface uses `O2Surface.initWithBytes:NULL`, which creates zeroed `NSMutableData`. Its concrete Foundation implementation allocates with `calloc`. The mask clip code therefore no longer clears the same full surface a second time. Allocation checks, zero coverage outside sampled support, mask intersections, interpolation, sampling order, ownership, and clip replay remain unchanged.

The owned Word789 stack sampled the removed clear through generic `memset_pattern4`, whose implementation calls `memmove` once per four bytes. This establishes avoidable work, not its fraction of total frame time or an input-stall cause. No end-to-end speedup is claimed.

## Verification

`tools/build-mask-surface-zero-tests OUTPUT_DIRECTORY` builds the owned Onyx surface control. Set `POMLET_ONYX_RUNTIME` to the desired provider link input. Nine fresh allocations cover padding, small surfaces, and 1064x850; old allocations are dirtied before release and every byte of each new allocation must be zero. It is an internal component control, not a native AppKit comparison.

The exact cached baseline relink matches canonical Onyx `17fcf67c1d42bbaf308652081e0cea29075ba75729b5302a4f15f88e8899253b`. Private candidate `709a773ea5dd1cf8ecdde2fee827f9f96ffc9041d942c677167eb25bbfad506a` changes only the builtin context object among 91 resolved objects. Both architecture slices preserve all export names and flags (1332 x64, 811 i386), imports, and dependencies.

The zero control and ten existing offscreen clients pass on both providers. Strict mask sampling compares all 442368 bytes exactly, including zero/outside support and transformed/nested clipping. SDK and borrowed-reader mask row controls compare 55296 bytes each; SDK and borrowed-reader span controls compare 92160 bytes each. Row and span callback-boundary assertions remain enabled. SourceIn coverage, named gray, alpha masks, clip restore, and rectangle-tail controls also pass. The existing public fixtures retain their earlier native evidence; this change does not add a new native-private API claim.

These gates use private provider paths with loader provenance and no windows, activation, desktop input, or Word launch. Canonical promotion and actual application timing remain separate steps.
