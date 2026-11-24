# Subview removal callbacks

NSView calls the old parent's public `willRemoveSubview:` hook before detaching
the child or removing ancestor-owned endpoint constraints. The ordinary callback
observes an attached child and active authored constraints. The default hook is
a no-op. Self and old parent are retained throughout the callback and removal.

`tools/build-constraint-update-test` builds `SubviewRemoval-sdk-test`. Its default
mode passes on native AppKit and Darling: ordinary removal, nested removal and
ordinary reparenting, with callback counts and constraint lifetime checks.
The old Darling implementation fails because it never calls the hook.

`SubviewRemoval-sdk-test --safety` is an additional Darling control for nested
reparenting and last-owner release during the callback. Native AppKit's nested
reparenting probe leaves the destination's subview array containing a child whose
superview is nil. Darling deliberately guards against this inconsistent state:
if the callback changed the child's parent, the outer removal stops. This safety
mode is not a native-equivalence claim.

All fixtures are unshown. No test needs a desktop window or application events.
