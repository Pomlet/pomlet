# Progress animation damage

Progress timers invalidate the indicator's painted extent. Marking the whole
view dirty previously selected its unclipped `visibleRect`, which can span the
entire dialog. An AppKit probe at a dialog-sized geometry reduced the requested region
from 782 by 570 to 17 by 16 pixels for a scaled 20-point indicator.

The minimum one-point circular stroke can extend outside circles smaller than
one point. Damage includes that overflow without changing the existing drawing
geometry. A native C raster probe passed 480 dirty/full comparisons; unexpanded
bounds failed 143 of those comparisons.

The replacement-runtime SDK fixtures are built with:

```sh
tools/build-swiftui-runtime OUTPUT ProgressDamage-sdk-test ProgressRepaint-sdk-test
```

Run them in Darling with the replacement SwiftUI provider. They locate the actual progress view and use
real timers in unshown windows; they are not native Apple SwiftUI oracles.

`tests/swiftui-sdk/ProgressDamage.swift` reproduces viewport-sized damage with the old provider and
passes at scales 1 and 0.8 with the update. `tests/swiftui-sdk/ProgressRepaint.swift` requires visible
phase changes for normal circles and bars, then compares incremental bitmap
updates with full redraws. All 36 comparisons pass, including fractional geometry
and tiny circles. Damage limited to unexpanded bounds fails a tiny-circle repaint
by 12 bytes once real arc drawing is enabled.
