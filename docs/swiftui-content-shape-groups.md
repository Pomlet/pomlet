# Content shapes on view groups

The private stack-expansion path opts the two existing contentShape modifiers
into group distribution. When their content implements NativeStackChildren,
ModifiedContent keeps the group's child keys and wraps each child in the same
modifier. Parent HStack/VStack spacing and ForEach identities remain owned by the
parent stack. Other modifiers remain unchanged; this does not generally flatten
arbitrary modifiers or clamp oversized views.

## Evidence and scope

A public offscreen SDK control compares plain ForEach rows with nested Group/
ForEach wrapped in ordinary and interaction-kind contentShape. It covers both
HStack and VStack spacing, row geometry and identity preservation after reordering,
removal and insertion. The detached markers have supported public sizeThatFits
and intrinsic size; no native window ordering, desktop capture or input is used.
`tools/build-content-shape-group-test OUTPUT` builds this fixture.

The initial and extended native controls pass: identical row geometry with and
without contentShape, parent spacing, both modifier forms and retained IDs after
updates. The unchanged Darling provider (SHA256 beginning 6b49b581) instead makes shaped rows
640 pixels
wide inside a 195-pixel parent, with x=-222.5 and lost parent spacing. This matches
a deep card subtree in the owned Word popup. Its first overflow is earlier:
a 1064-pixel wrapper centered in a 525-pixel root. These are separate observations;
this fixture alone does not establish that the group fix corrects that earlier
minimum width or completes popup layout.

The group-only candidate passes the initial and exact managed extended SDK
clients in Darling, including all four orientation/modifier cases and ID updates.
The unchanged provider fails the wrapped-width assertion. The provider review
preserves all 3795 existing export names and flags. Actual Word popup rendering
is still a separate application gate.

Native/target interaction-region parity is not established by this geometry test.
The existing per-child content-shape hit-test implementation is retained; no
pointer events are fabricated. Standalone NativeCollectionContent measurement
is a separate candidate and is excluded from this patch.

The fixture expresses Y as distance from the host's top using the public
isFlipped and bounds properties. This keeps order, spacing and geometry checks
strict across hosting-root coordinate systems. The current Darling hosting root
is a plain unflipped NSView; native control uses a flipped root. Root-orientation
parity is a separate issue and is not changed by this group patch.

## Word773 checkpoint

Word16.113.26091740 launched with the group-only provider
`5d3dfcc71f051b29cf8e8209aa5e0af8f5ab08f30372bed8eef9bcbb450ecc97`
on DISPLAY=:0 in the pomlet workspace, retaining its upright document paragraph.
The captured marketing popup still looks similarly clipped. A matching bounded
256-node snapshot has the same CollectionContainer widths and content-shape
frames as Word772, including the first525-to1064 overflow and deep640 branches.
The public group API regression is fixed, but this captured Word subtree has no
verified layout improvement yet. Further wrapper and hosting-root work remains.
