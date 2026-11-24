# SwiftUI proposed view size ABI

`ProposedViewSize` is frozen in the SDK. Its two optional `CGFloat` fields occupy
25 bytes with stride 32 and alignment 8, at offsets zero and sixteen.
The runtime now declares the same frozen contract.

The field layout alone was already correct, but a nonfrozen declaration changes
Swift's calling convention across library boundaries. A runtime measurement call
passed an opaque proposal indirectly while an SDK-compiled `sizeThatFits`
witness expected the frozen fields directly. The SDK grid fixture observed
stack-address bit patterns as tiny nonnil widths and heights instead of the
intended column widths and nil height.

Standalone SDK and owned fixtures verify layout, all optional combinations,
noinline proposal passing/returning, copying and mutation. The SDK grid fixture
provides the cross-provider regression by receiving actual column-width
proposals and checking resulting cell frames. No proposal fields or unrelated
layout APIs are added by this fix.
