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
window availability, retained lifetime and the zero-pane/editor resize sequence.
Word's `WDSplitView` overrides this addition hook; the previous implementation
never dispatched it. Actual Word rendering is a separate launch check.

Removal and reparenting callbacks remain separate compatibility gaps and are
not covered by this insertion change.

Build the fixture with:

    tools/darwin-swiftc -parse-as-library tests/appkit/SubviewCallbacks.swift -o /tmp/SubviewCallbacks-sdk-test
