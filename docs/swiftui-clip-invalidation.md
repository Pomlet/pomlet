# SwiftUI clip invalidation

Repeated updates of an unchanged owned clip no longer dirty its rendered
ancestor. Rectangle, RoundedRectangle, Capsule and UnevenRoundedRectangle compare
resolved Path, bounds and FillStyle against the last applied state. Custom
shapes remain conservative because their path may depend on shared mutable data.

Child updates still run. Each update installs the latest geometry closure even
when its path currently compares equal, preserving geometry changes at future
bounds. Resizing invalidates the clip independently of a parent update.

`tests/swiftui-sdk/NativeClipIdle.swift` is compiled against the Apple SDK and run
unchanged against both providers in Darling. The previous provider fails its
first unchanged Rectangle assertion; the candidate passes stable updates,
rendered ancestor damage, changed child text, both fill style flags, resizing,
bounds movement, changed geometry, future-bounds closure replacement and custom
shared state. No test window is opened. Public exports remain unchanged.

These checks establish fewer redundant redraw requests. Word CPU improvement
requires a separate comparison at matching geometry and process limits.
