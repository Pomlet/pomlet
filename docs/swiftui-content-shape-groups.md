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

The native controls pass: identical row geometry with and without contentShape,
parent spacing, both modifier forms and retained IDs after updates. Without group
distribution, shaped rows become 640 pixels wide inside a 195-pixel parent, with
x=-222.5 and lost parent spacing. The Darling SDK clients now pass all four
orientation/modifier cases and ID updates; the previous provider fails the
wrapped-width assertion. This fixture does not cover a wrapper that is already
wider than its root, which is a separate layout problem.

Native/target interaction-region parity is not established by this geometry test.
The existing per-child content-shape hit-test implementation is retained; no
pointer events are fabricated. Standalone NativeCollectionContent measurement
is separate.

The fixture expresses Y as distance from the host's top using the public
isFlipped and bounds properties. This keeps order, spacing and geometry checks
strict across hosting-root coordinate systems. Root orientation is handled
separately in `docs/swiftui-hosting-root-flip.md`.
