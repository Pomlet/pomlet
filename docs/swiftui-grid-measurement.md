# Native grid measurement

`NativeGridContent.sizeThatFits` delegates to the collection controller. Grid
measurement and placement share `gridGeometry`, which measures retained current
mounts and returns row frames and the required size. Measurement neither assigns
frames nor performs section pinning. Mount measurement keeps the existing stable
coordinator and captured environment snapshot.

Measured SDK rules:

- A finite width is preserved unless fixed tracks or flexible minimums require
  more width. Capped tracks can leave unused width.
- An unspecified width sums ideal widths of the first authored column count of
  flattened entries, including section supplements, then authored column gaps.
  Fixed tracks and minimums can expand this result. Later rows do not enlarge it.
- An infinite width returns zero size. A zero-width adaptive-only grid is empty;
  fixed tracks and flexible minimums can produce a nonzero minimum width.
- Empty content retains the track width with zero height.
- Section headers and footers span the offered width and count as separate rows.

`GridMeasurement.swift` is a native SDK public `Layout` oracle. Compile its owned
branch with `-D OWNED -Xfrontend -disable-access-control` together with the runtime
source; this accesses the private typed grid wrapper to exercise the same proposal
matrix. Both branches cover fixed, flexible, bounded, adaptive, mixed and overflow
tracks; sections, heterogeneous ideals, incomplete and empty rows. The owned
branch verifies all container and child frames remain unchanged while measuring.

`GridNested.swift` runs against the SDK and owned runtime. It checks HStack inside
a grid, grid inside HStack, row and track positions, updates using latest content,
retained mount identity and release of every nested controller.

The backend still realizes all grid children eagerly. Viewport virtualization and
unrelated host centering behavior are outside this measurement change. Nested
fixtures compare actual relative child frames rather than assuming an identical
host origin.
