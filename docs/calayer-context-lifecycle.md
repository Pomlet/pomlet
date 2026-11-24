# CALayerContext retirement

A detached layer-backed view may own a context before joining a parent layer
tree. Retiring that context must stop its scheduled timer, release retained
roots and preserve any ownership already transferred to an ancestor context.

`invalidate` clears the timer slot before invalidating and releasing the owned
timer. The existing timer creation already retains its scheduled timer.
`setLayer:` is an identity no-op, retains the incoming root and clears the old
root's context only when that root still belongs to this context. Deallocation
uses that setter to release both context and renderer root references. The
existing texture-deletion queue is now allocated and released, and ignores nil
IDs. `setSubwindow:nil` destroys the previous drawable and hides/releases its
window without attempting to create a drawable from a null native window.

`tests/quartzcore/ContextLifecycle.m` is compiled against the public macOS SDK
plus Cocotron's existing private CALayerContext header, and explicitly linked
to the built QuartzCore library. It initializes NSApplication to register
Darling's GL display, without creating or ordering a window. The test renders
red and green images in two independent detached contexts, transfers their
already-rendered trees to a third context, and verifies both colors, distinct
new texture IDs, same-root identity, transferred ownership, current GL context
preservation and complete layer/context cleanup. Implicit actions are disabled
so the geometry checks exercise ownership rather than animation timing.

The unchanged production provider fails timer lifetime with exit21. The
candidate passes the complete GL merge and lifetime fixture. Native NSView
attachment/detachment and Xvfb window cleanup are gated by the separate AppKit
context-ownership fixture; this internal class has no supported public native
CALayerContext API. Projection, transforms and animation timing are unchanged.
