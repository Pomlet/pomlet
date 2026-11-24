# Accessibility adjustable actions

`AccessibilityAdjustmentDirection` is a genuine nonfrozen Hashable and Sendable enum with increment/decrement cases and SDK-matching one-byte layout. Both `accessibilityAdjustableAction` overloads retain the supplied callback in the existing nonfrozen accessibility attachment modifier. Replacing the callback preserves other attachment values.

The owned regression uses a narrow `-disable-access-control` flag to invoke the declared private callback and inspect attachment preservation. It checks direction layout/tags, equality/hash behavior, callback replacement, both delivered directions, child copies/mounting and captured-owner release. The SDK regression checks the public return types, enum behavior, mounting and callback lifetime.

Native accessibility adjustment event delivery remains pending. Mounting retains the callback and displays the child without fabricating accessibility events.
