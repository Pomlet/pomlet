# Deferred split-view adjustment

Subview insertion preserves the supplied pane frames. An initially created
NSSplitView starts with layout pending; its layout calls the superclass and
then adjusts the panes. Child layout follows that adjustment. Adding a later
pane after layout does not independently mark the split dirty, matching the
native SDK observation; callers can request layout or explicitly adjust.

The SDK regression proves insertion is deferred, initial dirty state, root then
child layout ordering, later insertion, and zero-sized roots recovering after
growth in both orientations. Native and Darling pass; an implementation that
adjusts on insertion fails the untouched-pane insertion assertion.

This feature depends on the independently tested finite zero-pane allocation.
It preserves the existing resizeSubviewsWithOldSize delegate path. Decoder-time
adjustment and native divider-style thickness differences are not changed here.

Build with:

    tools/darwin-swiftc -parse-as-library tests/appkit/DeferredSplitLayout.swift -o OUTPUT_DIRECTORY/DeferredSplitLayout-sdk-test
