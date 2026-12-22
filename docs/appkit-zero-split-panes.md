# Initially zero-sized split panes

When the visible panes have no initial extent, proportional division has no
valid denominator. The split view lays them out using the native normal-space
allocation: two visible panes share the available span; with three or more,
the outer visible panes remain zero and the inner panes share that span.
Cumulative pixel rounding matches the native SDK oracle. Hidden panes retain
their frames and do not receive a share; existing divider gaps remain accounted
for. Positive initial weights use the unchanged proportional code.

The regression compares native and target frames for two through five panes,
both orientations, nonzero bounds origins and a hidden middle pane. It also
checks finite geometry for transient 0/1/2 pixel bounds and recovery after growth.

Tight-divider limitation: when the extent is no greater than the divider budget,
the target keeps finite zero-axis panes. Native constraint solving can produce
small overlapping or out-of-bounds panes in this underconstrained state; that
solver-specific tiny allocation is not reproduced here. Normal-space geometry
is checked exactly; tight-space checks assert finiteness and recovery only.

Build the SDK regression with:

    tools/darwin-swiftc -parse-as-library tests/appkit/ZeroSplitPanes.swift -o OUTPUT_DIRECTORY/ZeroSplitPanes-sdk-test
