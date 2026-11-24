# AppKit custom accessibility actions

NSAccessibilityCustomAction supports copied names and handlers, weak zeroing targets and selector accessors. NSObject accessibility storage retains custom action arrays and nil clears them. The retained array behavior matches a native mutable-array identity oracle, despite the SDK copy annotation.

The CustomAccessibilityActions regression checks handler invocation and replacement, owner release, weak target zeroing, selector calls, array identity/mutation, and view action clearing. These objects are callable from registered handlers; delivery from Linux assistive technology remains unsupported.
