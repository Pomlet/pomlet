# A single pane in NSSplitView

`adjustSubviews` fills a visible sole pane with the split view's bounds.
An empty split view remains unchanged. A hidden sole pane remains unchanged,
and the single-pane adjustment emits no split resize notifications, matching
native AppKit. Existing proportional resizing for multiple panes is unchanged.

The SDK regression checks both orientations, empty and zero-sized split views,
nonzero bounds origins, hidden panes, and notification behavior. Its document
sequence initializes a split at 640x480, adjusts a zero-sized pane, installs a
640x480 document child, then grows the split to 976x855. Native and corrected
Darling keep the document at 976x855. Before the fix, explicit adjustment leaves
the pane zero-sized and this sequence later inflates the document to1616x1335.
A genuinely zero-sized initial split still produces that larger child on native
macOS; the fixture preserves this behavior rather than normalizing all children.

Build the fixture with:

    tools/darwin-swiftc -parse-as-library tests/appkit/SingleSplitPane.swift -o /tmp/SingleSplitPane-sdk-test

Cocotron's existing `addSubview` also calls `adjustSubviews`; native AppKit does
not adjust immediately on addition. This patch retains that existing policy.
Attribution of Word's layout problem requires its actual adjustment call trace;
the public explicit-adjustment regression does not alone prove that call path.
