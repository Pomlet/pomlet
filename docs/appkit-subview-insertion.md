# Subview insertion callbacks

A newly attached child receives `viewWillMoveToSuperview` before attachment.
Its parent then receives `didAddSubview`, followed by the child's
`viewDidMoveToSuperview`. Window callbacks follow those superview callbacks.
In an attached parent, the child still reports no window inside the parent's
addition callback and its own superview callback, matching native AppKit.

Moving a child within its existing parent emits no hierarchy callbacks.
The insertion retains the child through callbacks, including a parent callback
that removes it. The default `didAddSubview` implementation is a no-op.

The native and Darling SDK fixture verifies callback order, attachment state,
window availability, retained lifetime and the zero-pane/editor resize sequence,
including a parent subclass that overrides `didAddSubview`, a hook the
previous implementation never dispatched.

Removal and reparenting callbacks are covered separately by
[subview removal callbacks](subview-removal-callback.md).

Build the fixture with:

    tools/darwin-swiftc -parse-as-library tests/appkit/SubviewCallbacks.swift -o OUTPUT_DIRECTORY/SubviewCallbacks-sdk-test
